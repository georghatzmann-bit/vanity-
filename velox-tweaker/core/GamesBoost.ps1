# VELOX - core/GamesBoost.ps1
# Spiele-Boost v2 (VELOX 4, docs/V4-GAMES.md): a boost PROFILE per game with real, game-appropriate effects.
# Which effects exist, and which ones VELOX picks for which game family, is DATA (data/games/boost.json); this
# file resolves it for one game on this PC (levels Auto / Angepasst), applies and reverts every effect through the
# journal, and measures with the Gaming Lab. The KI level (research -> plan -> apply -> measure) is core/GamesAuto.ps1.
# Only function definitions.
#
# Effects (kind): reg = CPU priority / strong GPU / fullscreen optimisation (shared code with game-boost),
# config = the game's settings file through the tuner's whitelisted schema, tweaks = catalog tweaks, cache = documented
# shader-cache folders (core/Clean.ps1 allow-list), launch = launch options (Steam, only with Steam closed),
# qos = DSCP policy (core/Network.ps1), session = one Gaming-Lab rule (power plan, standby purge, X3D cores, paused
# sync apps ... only while the game runs - the watcher reverts it when the game ends), advise = overlays / driver
# hints (VELOX only says where to switch them off, it changes nothing there).
# Nothing here promises FPS. Every effect says what it does, what it costs and how it is taken back.

# ================================================================== storage

function Get-VxBoostStore {
    $f = [IO.Path]::Combine((Get-VxGamesDir), 'profiles.json')
    if ([IO.File]::Exists($f)) {
        try { $s = ConvertTo-VxHashtable (Read-VxJsonFile $f); if ($s -is [hashtable] -and $s.games -is [hashtable]) { return $s } } catch { $null = $_ }
    }
    return @{ version = 1; games = @{} }
}

# A few words about one game's profile for the game list (level, how many effects VELOX applied, KI run known): no job, no live check.
function Get-VxGameProfileBrief($Store, [string]$Id) {
    $g = $null
    if ($null -ne $Store -and $null -ne $Store.games -and $Store.games.ContainsKey($Id)) { $g = $Store.games[$Id] }
    if ($null -eq $g) { return [ordered]@{ level = 'off'; applied = 0; ki = $false } }
    $n = 0
    $ap = Get-VxProp $g 'applied'
    if ($null -ne $ap -and $ap -is [hashtable]) { $n = $ap.Count }
    $lv = [string](Get-VxProp $g 'level' 'auto')
    if ($n -eq 0) { $lv = 'off' }
    return [ordered]@{ level = $lv; applied = $n; ki = ($null -ne (Get-VxProp $g 'ki')) }
}

function Save-VxBoostStore($S) {
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxGamesDir), 'profiles.json')) -InputObject $S
}

function Get-VxBoostGameState([string]$Id) {
    $s = Get-VxBoostStore
    $g = $s.games[$Id]
    if ($null -eq $g) { $g = @{} }
    foreach ($k in @('applied', 'toggles', 'history')) { if ($null -eq $g[$k]) { $g[$k] = $(if ($k -eq 'history') { @() } else { @{} }) } }
    if (-not $g.level) { $g['level'] = 'auto' }
    if (-not $g.goal) { $g['goal'] = 'balanced' }
    return $g
}

function Save-VxBoostGameState([string]$Id, $G) {
    $s = Get-VxBoostStore
    $G['updated'] = Get-VxNowIso
    $s.games[$Id] = $G
    Save-VxBoostStore $s
}

function Add-VxBoostHistory($G, [string]$Text) {
    $h = New-Object System.Collections.ArrayList
    [void]$h.Add([ordered]@{ t = (Get-VxNowIso); text = $Text })
    foreach ($x in @($G.history)) { if ($null -ne $x -and $h.Count -lt 40) { [void]$h.Add($x) } }
    $G['history'] = $h.ToArray()
}

# ================================================================== facts about the game and the PC

function Get-VxBoostData { return (Get-VxGamesData).boost }

function Get-VxBoostSource([string]$Id) {
    foreach ($s in @((Get-VxBoostData).sources)) { if ([string]$s.id -eq $Id) { return [ordered]@{ title = [string]$s.title; url = [string]$s.url; kind = [string]$s.kind } } }
    return $null
}

function Get-VxBoostHardware {
    $ctx = $global:VxCtx
    $prof = $ctx.State.profile
    if ($null -eq $prof) { $prof = Confirm-VxProfile }
    $hw = Get-VxTunerHardware $prof
    $cpu = $null
    try { $cpu = Get-VxLabCpuInfo } catch { $cpu = $null }
    return [ordered]@{
        ramGB = [double]$hw.ramGB; laptop = ([string]$hw.formFactor -eq 'laptop'); gpuVendor = [string]$hw.gpuVendor; gpu = [string]$hw.gpu; tier = [string]$hw.tier
        cpu = [string]$hw.cpu; monitorHz = [int]$hw.monitorHz; x3d = $(if ($null -ne $cpu) { [string]$cpu.x3d } else { 'none' }); x3dDual = ($null -ne $cpu -and [bool]$cpu.dual)
    }
}

# Process names (lower case, with .exe) that run right now. Testmodus: the Gaming Lab's fake processes, $VxCtx.TunerRunning
# and $VxCtx.GamesProcesses (tests).
function Get-VxGameRunningExes {
    $ctx = $global:VxCtx
    $names = New-Object System.Collections.Generic.List[string]
    if ($ctx.Simulate) {
        $lab = Get-VxLabShared
        foreach ($k in @($lab.simProcs.Keys)) { $names.Add(([string]$k + '.exe').ToLowerInvariant()) }
        foreach ($k in @(Get-VxProp $ctx 'TunerRunning' @())) { if ($k) { $names.Add(([string]$k).ToLowerInvariant()) } }
        foreach ($k in @(Get-VxProp $ctx 'GamesProcesses' @())) { if ($k) { $names.Add(([string]$k).ToLowerInvariant()) } }
        try { $fs = Get-VxTunerFs; foreach ($k in @($fs.running)) { if ($k) { $names.Add(([string]$k).ToLowerInvariant()) } } } catch { $null = $_ }
        if (-not $ctx.Windows) { return $names.ToArray() }
    }
    foreach ($p in @([Diagnostics.Process]::GetProcesses())) {
        try {
            $n = ($p.ProcessName + '.exe').ToLowerInvariant()
            # javaw.exe runs every Java program (Minecraft, but also IDEs, JDownloader, ...): only count it when it is Minecraft.
            if ($n -eq 'javaw.exe' -and -not (Test-VxJavaIsMinecraft ([string]$p.MainWindowTitle) (Get-VxProcessCommandLine ([int]$p.Id)))) { continue }
            $names.Add($n)
        } catch { $null = $_ } finally { $p.Dispose() }
    }
    return $names.ToArray()
}

# Is this javaw.exe Minecraft? Window title "Minecraft 1.21..." / launcher windows, or a command line with net.minecraft / .minecraft / minecraft.jar.
function Test-VxJavaIsMinecraft([string]$Title, [string]$CommandLine) {
    if ($Title -match '(?i)minecraft') { return $true }
    if ($CommandLine -match '(?i)minecraft') { return $true }
    return $false
}

function Get-VxProcessCommandLine([int]$ProcessId) {
    try {
        $w = Get-CimInstance -ClassName Win32_Process -Filter ('ProcessId = ' + $ProcessId) -ErrorAction Stop
        if ($null -ne $w) { return [string]$w.CommandLine }
    } catch { $null = $_ }
    return ''
}

# Does this game run right now? (exe name, FiveM build names folded in, plus the processes of its tuner schema)
function Test-VxGameRunning($E) {
    $exe = [string](Get-VxProp $E 'exe' '')
    $run = @(Get-VxGameRunningExes)
    $rx = '^' + (Get-VxLabExeRegex $exe) + '$'
    foreach ($n in $run) { if ($exe -and $n -match $rx) { return $true } }
    $sch = $null
    try { $sch = Find-VxTunerSchema $E } catch { $sch = $null }
    if ($null -ne $sch) { foreach ($pat in @($sch.processes)) { foreach ($n in $run) { if ($n -like ([string]$pat).ToLowerInvariant()) { return $true } } } }
    return $false
}

function Test-VxSteamRunning {
    # steam.exe / steamwebhelper.exe = the open Steam client that rewrites its settings on exit. SteamService.exe (the "Steam Client Service")
    # is a Windows service that can linger after Steam was closed - it does not touch the settings, so it must not count (false "Steam läuft").
    foreach ($n in @(Get-VxGameRunningExes)) { if ($n -match '^(steam|steamwebhelper)\.exe$') { return $true } }
    return $false
}

function Assert-VxSteamClosed { if (Test-VxSteamRunning) { throw 'Schließ Steam zuerst (auch im Infobereich): Steam überschreibt seine Einstellungen sonst beim Beenden.' } }

# Everything the profile needs to know about one game entry (library entry of core/Games.ps1 / Extras.ps1).
function Get-VxBoostFacts($E) {
    $schema = $null
    try { $schema = Find-VxTunerSchema $E } catch { $schema = $null }
    $schemaId = ''
    if ($null -ne $schema) { $schemaId = [string]$schema.id }
    $family = [string](Get-VxProp $E 'family' 'generic')
    $gameKey = [string](Get-VxProp $E 'familyGame' '')
    if (-not $gameKey -and $null -ne $schema -and -not [string](Get-VxProp $schema 'template' '')) { $gameKey = $schemaId }
    $bd = Get-VxBoostData
    $gp = $null
    if ($gameKey -and $null -ne $bd.games) { $gp = $bd.games[$gameKey] }
    $path = [string](Get-VxProp $E 'path' '')
    $steam = ''
    if ([string](Get-VxProp $E 'source' '') -eq 'steam' -and [string](Get-VxProp $E 'appid' '') -match '^\d{1,10}$') { $steam = [string]$E.appid }
    return [ordered]@{
        id = [string]$E.id; name = [string]$E.name; exe = (Get-VxPathLeaf $path); path = $path; source = [string](Get-VxProp $E 'source' ''); family = $family
        gameKey = $gameKey; schema = $schema; schemaId = $schemaId; gameProfile = $gp; steamApp = $steam
        online = [bool](Get-VxProp $gp 'online' $false); competitive = ($null -ne $schema -and [bool](Get-VxProp $schema 'competitive' $false))
        tunerKey = [string](Get-VxProp $E 'tunerKey' (Get-VxGameTunerKey ([string]$E.id) $family $gameKey))
    }
}

# ================================================================== effects of one game

# The ids VELOX picks in "Auto" for this game: family list + the game's own additions - its own skips.
function Get-VxBoostAutoIds($Facts) {
    $bd = Get-VxBoostData
    $fam = $bd.families[[string]$Facts.family]
    if ($null -eq $fam) { $fam = $bd.families['generic'] }
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($i in @($fam.auto)) { $ids.Add([string]$i) }
    foreach ($i in @(Get-VxProp $Facts.gameProfile 'add' @())) { if (-not $ids.Contains([string]$i)) { $ids.Add([string]$i) } }
    foreach ($i in @(Get-VxProp $Facts.gameProfile 'skip' @())) { [void]$ids.Remove([string]$i) }
    return $ids.ToArray()
}

# Why an effect does not apply to this game / PC, or ''. $When = the effect's "when" map.
function Get-VxBoostNotApplicable($When, $Facts, $Hw) {
    if ($null -eq $When) { return '' }
    if ([bool](Get-VxProp $When 'exe' $false) -and -not (Test-VxExePath ([string]$Facts.path))) { return 'Der Pfad zur .exe des Spiels ist unbekannt.' }
    if ([bool](Get-VxProp $When 'schema' $false)) {
        if ($null -eq $Facts.schema -or [string]$Facts.schema.mode -ne 'files') { return 'Für dieses Spiel kennt VELOX keine Einstellungsdatei, die es anfassen darf (die Windows-Wirkungen gelten trotzdem).' }
    }
    if ([bool](Get-VxProp $When 'x3d' $false) -and -not $Hw.x3dDual) { return 'Nur bei Ryzen X3D mit zwei Chiplets nötig – dein Prozessor braucht das nicht.' }
    if ([bool](Get-VxProp $When 'desktop' $false) -and $Hw.laptop) { return 'Auf Laptops lässt VELOX den Energieplan in Ruhe (Akku und Hitze).' }
    $ram = Get-VxProp $When 'ramMaxGB'
    if ($null -ne $ram -and [double]$Hw.ramGB -gt [double]$ram) { return ('Dein PC hat genug Arbeitsspeicher ({0} GB) – nicht nötig.' -f (Format-VxNumber $Hw.ramGB 0)) }
    if ([bool](Get-VxProp $When 'online' $false) -and -not $Facts.online) { return 'Nur für Online-Spiele.' }
    return ''
}

function ConvertTo-VxBoostEffectDto($Def, [string]$IdOverride = '') {
    $id = [string]$Def.id
    if ($IdOverride) { $id = $IdOverride }
    $src = @()
    foreach ($s in @(Get-VxProp $Def 'sources' @())) { $x = Get-VxBoostSource ([string]$s); if ($null -ne $x) { $src += $x } }
    return [ordered]@{
        id = $id; kind = [string]$Def.kind; group = [string]$Def.group; label = [string]$Def.label; why = [string]$Def.why; effect = [string]$Def.effect; tradeoff = [string]$Def.tradeoff
        risk = [string]$Def.risk; reversible = [bool]$Def.reversible; measurable = [bool]$Def.measurable; sources = $src
        state = 'off'; selected = $false; auto = $false; applied = $false; byVelox = $false; na = ''; items = @(); waiting = ''
    }
}

# Texts for a catalog tweak that became an effect of its own (tweak:<id>).
function New-VxBoostTweakEffect($Def, $T) {
    $dto = ConvertTo-VxBoostEffectDto $Def ('tweak:' + [string]$T.id)
    $dto.label = [string]$T.name
    $why = [string](Get-VxProp $T 'desc' '')
    if ($why) { $dto.why = $why }
    $info = [string](Get-VxProp $T 'info' '')
    if ($info) { $dto.effect = $info }
    $dto.tradeoff = [string](Get-VxProp $T 'warning' '')
    if (-not $dto.tradeoff.Trim()) { $dto.tradeoff = 'Keine Nachteile bekannt.' }
    $dto.risk = $(if ([string]$T.risk -eq 'safe') { 'safe' } else { 'low' })
    $dto['tweakId'] = [string]$T.id
    return $dto
}

# The effect list for one game: every effect of the catalog resolved for this game and PC (not applicable
# ones included, with the reason), before any level picks.
function Get-VxBoostEffects($E, $Facts, $Hw, [string]$Goal) {
    $bd = Get-VxBoostData
    $out = New-Object System.Collections.ArrayList
    $running = Test-VxGameRunning $E
    foreach ($def in @($bd.effects)) {
        $kind = [string]$def.kind
        $na = Get-VxBoostNotApplicable $def.when $Facts $Hw
        $skipNote = ''
        if ($null -ne $Facts.gameProfile -and (@(Get-VxProp $Facts.gameProfile 'skip' @()) -contains [string]$def.id)) { $na = [string](Get-VxProp $Facts.gameProfile 'note' 'Für dieses Spiel gesperrt.') }
        switch ($kind) {
            'tweaks' {
                $ids = @('gaming.gamedvr-off', 'gaming.gamemode-on')
                if ($null -ne $Facts.schema) { $ids = @(@($Facts.schema.tweaks) | ForEach-Object { [string]$_ }) }
                foreach ($tid in $ids) {
                    if ($tid -match '^games\.[a-z0-9-]+-priority$') { continue }
                    $t = Get-VxTweak $tid
                    if ($null -eq $t -or [string]$t.risk -eq 'risky') { continue }
                    $d = New-VxBoostTweakEffect $def $t
                    $st = ''
                    try { $st = [string]$global:VxCtx.State.statuses[$tid] } catch { $st = '' }
                    if ($st -eq 'na') { $d.na = 'Passt nicht zu diesem PC.' }
                    elseif ($na) { $d.na = $na }
                    $d.applied = ($st -eq 'applied')
                    $d['parent'] = 'tweaks'
                    [void]$out.Add($d)
                }
            }
            'launch' {
                $d = ConvertTo-VxBoostEffectDto $def
                $items = @()
                if ($null -ne $Facts.schema) { foreach ($lo in @($Facts.schema.launchOptions)) { if ($null -ne $lo -and (Test-VxTunerLaunchText ([string]$lo.text))) { $items += [ordered]@{ text = [string]$lo.text; why = [string]$lo.why; where = [string]$lo.where } } } }
                $d.items = $items
                $d['canApply'] = $false
                if ($items.Count -eq 0) { $d.na = 'Für dieses Spiel gibt es keine geprüften Startoptionen.' }
                elseif ($Facts.steamApp) {
                    $fs = Get-VxTunerFs
                    $files = @(Resolve-VxTunerConfigFiles $fs '%STEAM%\userdata\*\config\localconfig.vdf')
                    $d['canApply'] = ($files.Count -gt 0)
                }
                $d['copyOnly'] = (-not [bool]$d.canApply -and $items.Count -gt 0)
                [void]$out.Add($d)
            }
            'cache' {
                $d = ConvertTo-VxBoostEffectDto $def
                $items = @(Get-VxBoostCacheItems $Facts $Hw)
                $d.items = $items
                $found = @($items | Where-Object { $_.found })
                if ($found.Count -eq 0) { $d.na = 'Keine Shader-Caches gefunden.' }
                if ($running -and -not $d.na) { $d.waiting = 'game-close' }
                [void]$out.Add($d)
            }
            'config' {
                $d = ConvertTo-VxBoostEffectDto $def
                if ($na) { $d.na = $na }
                else {
                    $pv = Get-VxBoostConfigPreview $E $Facts $Goal
                    $d['preview'] = $pv
                    if (-not $pv.configFound) { $d.na = 'Die Einstellungsdatei gibt es noch nicht – starte das Spiel einmal und ändere eine Grafikoption, dann legt es sie an.' }
                    elseif (@($pv.changes).Count -eq 0) { $d['naIfNotMine'] = 'Die Einstellungen passen schon zu diesem Ziel.' }
                    if ($running -and -not $d.na) { $d.waiting = 'game-close' }
                    foreach ($s in @($Facts.schema.sources)) { $x = Get-VxBoostSchemaSource $Facts.schema ([string]$s.id); if ($null -ne $x -and @($d.sources | Where-Object { $_.url -eq $x.url }).Count -eq 0) { $d.sources += $x } }
                }
                [void]$out.Add($d)
            }
            'advise' {
                $d = ConvertTo-VxBoostEffectDto $def
                if ([string]$def.id -eq 'overlays') { $d.items = @(Get-VxBoostOverlays) }
                else { $d.items = @(Get-VxBoostDriverHints $Hw) }
                $d.state = 'advice'
                [void]$out.Add($d)
            }
            default {
                $d = ConvertTo-VxBoostEffectDto $def
                if ($na) { $d.na = $na }
                if ([string]$def.id -eq 'dscp') {
                    $d['params'] = @{ dscp = [int](Get-VxProp (Get-VxProp $def 'params') 'dscp' 46) }
                    if (-not $d.na -and -not (Test-VxNetExeName ([string]$Facts.exe))) { $d.na = 'Der Programmname eignet sich nicht für eine Netzwerk-Richtlinie.' }
                }
                [void]$out.Add($d)
            }
        }
    }
    return $out.ToArray()
}

function Get-VxBoostSchemaSource($Schema, [string]$Id) {
    $m = Get-VxTunerSources $Schema
    $s = $m[$Id]
    if ($null -eq $s) { return $null }
    return [ordered]@{ title = [string]$s.title; url = [string]$s.url; kind = [string]$s.kind }
}

# Overlay and capture programs that run right now (data/games/advice.json), with where to switch them off.
function Get-VxBoostOverlays {
    $run = @(Get-VxGameRunningExes)
    $out = @()
    foreach ($o in @((Get-VxGamesData).advice.overlays)) {
        $hit = @()
        foreach ($p in @($o.procs)) { if ($run -contains ([string]$p).ToLowerInvariant()) { $hit += [string]$p } }
        if ($hit.Count -eq 0) { continue }
        $out += [ordered]@{ id = [string]$o.id; name = [string]$o.name; kind = [string]$o.kind; level = [string]$o.level; running = $hit; where = [string]$o.where; why = [string]$o.why; tweak = [string](Get-VxProp $o 'tweak' '') }
    }
    return $out
}

function Get-VxBoostDriverHints($Hw) {
    $d = (Get-VxGamesData).advice.driver
    $v = [string]$Hw.gpuVendor
    $out = @()
    if ($d.ContainsKey($v)) { foreach ($i in @($d[$v].items)) { $out += [ordered]@{ id = [string]$i.id; vendor = [string]$d[$v].name; text = [string]$i.text; why = [string]$i.why } } }
    foreach ($i in @($d['any'].items)) { $out += [ordered]@{ id = [string]$i.id; vendor = [string]$d['any'].name; text = [string]$i.text; why = [string]$i.why } }
    return $out
}

# ------------------------------------------------------------------ shader caches (documented folders only)

# The cache folders that exist for this GPU / game with their size: @( @{ id; label; paths; bytes; files; found; note } ).
# Sizes come from the cleaning engine's own measuring, so a folder outside its allow-list is never touched.
function Get-VxBoostCacheItems($Facts, $Hw) {
    $out = @()
    $vendor = [string]$Hw.gpuVendor
    foreach ($c in @((Get-VxGamesData).advice.caches)) {
        $cv = [string]$c.vendor
        if ($cv -ne 'any' -and $cv -ne $vendor) { continue }
        $paths = @($c.paths | ForEach-Object { [string]$_ })
        if ([bool](Get-VxProp $c 'steam' $false)) {
            if (-not $Facts.steamApp) { continue }
            $paths = @($paths | ForEach-Object { $_.Replace('{appid}', [string]$Facts.steamApp) })
        }
        $tw = New-VxBoostCacheTweak ('games.cache.' + [string]$c.id) ([string]$c.label) $paths
        $m = $null
        try { $m = Measure-VxCleanTweak $tw } catch { $m = $null }
        $bytes = 0L; $files = 0; $found = $false
        if ($null -ne $m) { $bytes = [long]$m.bytes; $files = [int]$m.files; $found = ([bool]$m.found -and ($bytes -gt 0 -or $files -gt 0)) }
        $out += [ordered]@{ id = [string]$c.id; label = [string]$c.label; paths = $paths; bytes = $bytes; files = $files; found = $found; note = [string]$c.note }
    }
    return $out
}

# A throw-away "action" tweak for the cleaning engine (it validates every path against its allow-list).
function New-VxBoostCacheTweak([string]$Id, [string]$Name, [string[]]$Paths) {
    return [pscustomobject]@{ id = $Id; name = $Name; kind = 'action'; tier = 'quick'; risk = 'safe'; actions = @([pscustomobject]@{ type = 'clean'; paths = @($Paths) }) }
}

# ------------------------------------------------------------------ config values (through the tuner)

# What the tuner's knowledge base would change in the game's settings file for this goal (nothing is written).
function Get-VxBoostConfigPreview($E, $Facts, [string]$Goal) {
    $pv = [ordered]@{ goal = $Goal; goalLabel = (Get-VxTunerGoalLabel $Goal); configFound = $false; configLabel = ''; changes = @(); alreadySet = 0; schemaId = [string]$Facts.schemaId; key = [string]$Facts.tunerKey; note = '' }
    $sd = $null
    try { $sd = New-VxTunerSessionData ([pscustomobject]@{ key = [string]$Facts.tunerKey; goal = $Goal; game = [pscustomobject]@{ id = [string]$Facts.id; name = [string]$Facts.name; path = [string]$Facts.path; source = [string]$Facts.source } }) }
    catch { $pv.note = [string]$_.Exception.Message; return $pv }
    $cfgs = @($sd.analysis.configs | Where-Object { $_.found })
    if ($cfgs.Count -eq 0) { return $pv }
    $pv.configFound = $true
    $pv.configLabel = [string]$cfgs[0].label
    $parsed = New-VxTunerKbParsed $sd $Facts.schema
    $plan = ConvertTo-VxTunerPlan $sd $Facts.schema $parsed 'offline' 'Wissensbasis' @{} $true
    $pv.changes = @(@($plan.changes) | Where-Object { [string]$_.kind -eq 'file' } | ForEach-Object { [ordered]@{ label = [string]$_.label; group = [string]$_.group; fromLabel = [string]$_.fromLabel; toLabel = [string]$_.toLabel; why = [string]$_.why; effect = [string]$_.effect; tradeoff = [string]$_.tradeoff; risk = [string]$_.risk; lowersQuality = [bool]$_.lowersQuality } })
    $pv.alreadySet = [int]$plan.alreadySet
    return $pv
}

# ================================================================== the profile (levels)

function Get-VxBoostLevels { return @((Get-VxBoostData).levels | ForEach-Object { [ordered]@{ id = [string]$_.id; name = [string]$_.name; desc = [string]$_.desc } }) }

function Get-VxBoostGroups {
    return @(
        [ordered]@{ id = 'cpu'; label = 'Prozessor' }, [ordered]@{ id = 'gpu'; label = 'Grafikkarte' }, [ordered]@{ id = 'game'; label = 'Das Spiel selbst' },
        [ordered]@{ id = 'windows'; label = 'Windows' }, [ordered]@{ id = 'session'; label = 'Nur während das Spiel läuft' }, [ordered]@{ id = 'cache'; label = 'Zwischenspeicher' },
        [ordered]@{ id = 'network'; label = 'Netzwerk' }, [ordered]@{ id = 'advice'; label = 'Hinweise (VELOX ändert hier nichts)' }
    )
}

# Does this effect currently hold on the PC? Live where cheap, else what VELOX itself applied.
function Update-VxBoostLiveState($Effects, $E, $Facts, $State) {
    $b = $null
    if ($Facts.path) { try { $b = Get-VxGameBoostState $Facts.path } catch { $b = $null } }
    $rule = $null
    $rid = [string](Get-VxProp (Get-VxProp $State 'labRule') 'id' '')
    if ($rid) { try { $rule = @(Get-VxLabRules | Where-Object { [string]$_.id -eq $rid })[0] } catch { $rule = $null } }
    $pol = @()
    try { $pol = @(Get-VxNetQosPolicies) } catch { $pol = @() }
    foreach ($d in $Effects) {
        $id = [string]$d.id
        $d.byVelox = $State.applied.ContainsKey($id)
        switch ($id) {
            'priority' { if ($null -ne $b) { $d.applied = [bool]$b.priority } }
            'gpu' { if ($null -ne $b) { $d.applied = [bool]$b.gpu } }
            'fso' { if ($null -ne $b) { $d.applied = [bool]$b.fso } }
            'dscp' { $nm = 'VELOX-' + (($Facts.exe -replace '(?i)\.exe$', '') -replace '[^A-Za-z0-9._-]', '-'); $d.applied = (@($pol | Where-Object { [string]$_.name -eq $nm }).Count -gt 0) }
            'config' { $d.applied = ($d.byVelox -and @(Get-VxBoostConfigActive $State).Count -gt 0) }
            'launch' { $d.applied = $d.byVelox }
            default {
                if ($id -like 'session-*') {
                    $flag = Get-VxBoostSessionFlag $id
                    $on = $false
                    if ($null -ne $rule -and $flag) { if ($flag -eq 'apps') { $on = (@(Get-VxProp $rule 'apps' @()).Count -gt 0) } else { $on = [bool](Get-VxProp $rule $flag $false) } }
                    $d.applied = ($on -and $d.byVelox)
                }
            }
        }
    }
}

# The Gaming-Lab rule switch an effect "session-*" stands for (power, x3d, purge, quiet, timer, apps).
function Get-VxBoostSessionFlag([string]$Id) {
    $d = Get-VxBoostEffectDef $Id
    if ($null -eq $d -or $null -eq $d.rule) { return '' }
    foreach ($k in @('power', 'x3d', 'purge', 'quiet', 'timer', 'apps')) { if ($d.rule.ContainsKey($k)) { return $k } }
    return ''
}

function Get-VxBoostEffectDef([string]$Id) {
    foreach ($d in @((Get-VxBoostData).effects)) { if ([string]$d.id -eq $Id) { return $d } }
    return $null
}

# Active (not reverted) file changes of the tuner session the boost applied.
function Get-VxBoostConfigActive($State) {
    $sid = [string](Get-VxProp (Get-VxProp $State 'config') 'session' '')
    if (-not $sid) { return @() }
    $s = Get-VxTunerSession $sid
    if ($null -eq $s) { return @() }
    return @(Get-VxTunerActiveChanges $s | Where-Object { [string]$_.kind -eq 'file' })
}

# Marks what each level wants: auto = the data's pick, custom = the user's toggles (default: what is applied or auto), ki = the KI run's picks.
function Set-VxBoostSelection($Effects, $Facts, [string]$Level, $Toggles, $State) {
    $autoIds = @(Get-VxBoostAutoIds $Facts)
    $ki = @(Get-VxProp (Get-VxProp $State 'ki') 'effects' @())
    foreach ($d in $Effects) {
        $id = [string]$d.id
        # "nothing left to change" counts as not applicable - unless VELOX itself made it so (then it must stay selectable, or the next run would take it back)
        if ([string](Get-VxProp $d 'naIfNotMine' '') -and -not $d.byVelox) { $d.na = [string]$d.naIfNotMine }
        $parent = [string](Get-VxProp $d 'parent' $id)
        $isAuto = ($autoIds -contains $parent) -and -not $d.na -and ([string]$d.kind -ne 'advise')
        $d.auto = $isAuto
        if ([string]$d.kind -eq 'advise') { $d.selected = $false; continue }
        if ($d.na) { $d.selected = $false; $d.state = 'na'; continue }
        $sel = $isAuto
        if ($Level -eq 'custom') {
            if ($Toggles.ContainsKey($id)) { $sel = [bool]$Toggles[$id] }
            elseif ($d.byVelox -or $d.applied) { $sel = $true }
        } elseif ($Level -eq 'ki') { $sel = ($ki -contains $id) }
        elseif ($Level -eq 'off') { $sel = $false }
        $d.selected = $sel
        if ($sel -and $d.applied) { $d.state = 'on' } elseif ($sel) { $d.state = 'will-apply' } elseif ($d.byVelox) { $d.state = 'will-revert' } else { $d.state = 'off' }
        if ($d.waiting -and $sel -and -not $d.applied) { $d.state = 'waiting' }
    }
}

# The whole profile of one game for the UI (job game-profile and the answer of game-profile-apply).
function Get-VxBoostProfileDto($E, [string]$Level = '', $Toggles = $null, [string]$Goal = '') {
    $state = Get-VxBoostGameState ([string]$E.id)
    if (-not $Level) { $Level = [string]$state.level }
    if (@('auto', 'custom', 'ki', 'off') -notcontains $Level) { $Level = 'auto' }
    if (-not $Goal) { $Goal = [string]$state.goal }
    if ((Get-VxTunerGoalIds) -notcontains $Goal) { $Goal = 'balanced' }
    if ($null -eq $Toggles) { $Toggles = @{}; foreach ($k in @($state.toggles.Keys)) { $Toggles[$k] = $state.toggles[$k] } }
    $facts = Get-VxBoostFacts $E
    $hw = Get-VxBoostHardware
    $eff = @(Get-VxBoostEffects $E $facts $hw $Goal)
    Update-VxBoostLiveState $eff $E $facts $state
    Set-VxBoostSelection $eff $facts $Level $Toggles $state
    $sel = @($eff | Where-Object { $_.selected })
    $applied = @($eff | Where-Object { $_.applied -and [string]$_.kind -ne 'advise' })
    $running = Test-VxGameRunning $E
    $needsClosed = @($eff | Where-Object { $_.selected -and ($_.kind -eq 'config' -or $_.kind -eq 'cache') -and -not $_.applied }).Count -gt 0
    $competitive = [bool]$facts.competitive
    $goals = @((Get-VxTunerData).common.goals | Where-Object { -not [bool](Get-VxProp $_ 'competitiveOnly' $false) -or $competitive } | ForEach-Object { [ordered]@{ id = [string]$_.id; label = [string]$_.label; desc = [string]$_.desc } })
    $bench = Get-VxProp $state 'bench'
    return [ordered]@{
        game = [ordered]@{ id = [string]$E.id; name = [string]$E.name; exe = $facts.exe; path = $facts.path; source = $facts.source; family = $facts.family; familyName = (Get-VxGameFamilyLabel $facts.family); familyGame = $facts.gameKey; variant = (Get-VxProp $E 'variant'); tunerKey = $facts.tunerKey; online = $facts.online; competitive = $competitive; running = $running }
        level = $Level; goal = $Goal; goals = $goals; levels = (Get-VxBoostLevels); groups = (Get-VxBoostGroups)
        effects = $eff
        summary = [ordered]@{ selected = $sel.Count; applied = $applied.Count; advice = @($eff | Where-Object { $_.kind -eq 'advise' -and @($_.items).Count -gt 0 }).Count; na = @($eff | Where-Object { $_.na }).Count; needsGameClosed = $needsClosed; running = $running; measurable = @($sel | Where-Object { $_.measurable }).Count }
        bench = $bench; history = @($state.history); ki = (Get-VxProp $state 'ki'); family = (Get-VxGameFamilyDto $facts.family); hardware = $hw
        honesty = 'VELOX verspricht keine FPS. Jede Wirkung sagt, was sie tut und was sie kostet; wer es wissen will, misst Vorher/Nachher mit dem Gaming Lab. Alles lässt sich zurücknehmen.'
    }
}

# ================================================================== Steam launch options (nested VDF)

# Finds Software/Valve/Steam/apps/<appid> in a Steam localconfig.vdf: @{ open; close; pairs = @{ key(lower) = @{ start; length; value } } }
# or $null. Reads text only; nothing is changed here.
function Read-VxVdfApp([string]$Text, [string]$AppId) {
    $target = (@('software', 'valve', 'steam', 'apps', $AppId.ToLowerInvariant()) -join '/')
    $stack = New-Object System.Collections.ArrayList
    $pending = $null
    $node = $null
    $i = 0
    $n = $Text.Length
    while ($i -lt $n) {
        $c = $Text[$i]
        if ($c -eq '"') {
            $j = $i + 1
            while ($j -lt $n) {
                $ch = $Text[$j]
                if ($ch -eq '\' -and $j + 1 -lt $n) { $j += 2; continue }
                if ($ch -eq '"') { break }
                $j++
            }
            if ($j -ge $n) { break }
            $tok = @{ value = $Text.Substring($i + 1, $j - $i - 1); start = $i + 1; length = $j - $i - 1 }
            if ($null -eq $pending) { $pending = $tok }
            else {
                if ($null -ne $node -and $null -eq $node.close -and $stack.Count -eq $node.depth) { $node.pairs[([string]$pending.value).ToLowerInvariant()] = $tok }
                $pending = $null
            }
            $i = $j + 1
            continue
        }
        if ($c -eq '{') {
            [void]$stack.Add(([string](Get-VxProp $pending 'value' '')).ToLowerInvariant())
            $pending = $null
            if ($null -eq $node -and $stack.Count -ge 5) {
                $tail = @($stack.ToArray())[($stack.Count - 5)..($stack.Count - 1)]
                if (($tail -join '/') -eq $target) { $node = @{ open = $i; close = $null; depth = $stack.Count; pairs = @{} } }
            }
        } elseif ($c -eq '}') {
            if ($null -ne $node -and $null -eq $node.close -and $stack.Count -eq $node.depth) { $node.close = $i }
            if ($stack.Count -gt 0) { $stack.RemoveAt($stack.Count - 1) }
            $pending = $null
        }
        $i++
    }
    if ($null -ne $node -and $null -ne $node.close) { return $node }
    return $null
}

function ConvertFrom-VxVdfString([string]$S) { return ($S.Replace('\\', [string][char]1).Replace('\"', '"').Replace([string][char]1, '\')) }
function ConvertTo-VxVdfString([string]$S) { return ($S.Replace('\', '\\').Replace('"', '\"')) }

# New file text with the LaunchOptions of the app set to $NewValue (adds the key when the app has none).
function Set-VxVdfLaunchValue([string]$Text, $Node, [string]$NewValue) {
    $esc = ConvertTo-VxVdfString $NewValue
    if ($Node.pairs.ContainsKey('launchoptions')) {
        $p = $Node.pairs['launchoptions']
        return $Text.Remove([int]$p.start, [int]$p.length).Insert([int]$p.start, $esc)
    }
    $nl = "`n"
    if ($Text.Contains("`r`n")) { $nl = "`r`n" }
    $ls = $Text.LastIndexOf("`n", [int]$Node.close)
    $lineStart = $ls + 1
    $indent = $Text.Substring($lineStart, [int]$Node.close - $lineStart)
    if ($indent.Trim().Length -ne 0) { return $null }
    return $Text.Insert($lineStart, ($indent + "`t" + '"LaunchOptions"' + "`t`t" + '"' + $esc + '"' + $nl))
}

# $Current with $Add appended (those not already in it), or with $Remove cut out.
function Merge-VxLaunchText([string]$Current, [string[]]$Add, [string[]]$Remove) {
    $t = ' ' + $Current.Trim() + ' '
    foreach ($r in @($Remove)) { if ($r) { $t = [regex]::Replace($t, '(?<=\s)' + [regex]::Escape($r) + '(?=\s)', ' ') } }
    $t = ([regex]::Replace($t, '\s+', ' ')).Trim()
    foreach ($a in @($Add)) { if ($a -and -not [regex]::IsMatch(' ' + $t + ' ', '(?<=\s)' + [regex]::Escape($a) + '(?=\s)')) { $t = ($t + ' ' + $a).Trim() } }
    return $t
}

# Puts the options into (On) or takes them out of (Off) the launch options of a Steam game, in every account's
# localconfig.vdf that already has the game. Steam must be closed. Byte-exact backup, journalled (op gamecfg),
# read back. Returns @{ files = n; options }.
function Set-VxBoostSteamLaunch($J, $Facts, [string[]]$Options, [bool]$On) {
    Assert-VxSteamClosed
    $fs = Get-VxTunerFs
    $files = @(Resolve-VxTunerConfigFiles $fs '%STEAM%\userdata\*\config\localconfig.vdf')
    if ($files.Count -eq 0) { throw 'VELOX findet Steams Einstellungsdatei nicht (localconfig.vdf).' }
    $sid = New-VxTunerSessionId
    $bdir = Get-VxTunerBackupDir $sid
    $done = 0
    $k = 0
    foreach ($path in $files) {
        $f = Read-VxTunerFile $fs $path
        $dec = ConvertFrom-VxTunerBytes $f.bytes
        if (-not $dec.ok) { continue }
        $node = Read-VxVdfApp $dec.text ([string]$Facts.steamApp)
        if ($null -eq $node) { continue }
        $cur = ''
        if ($node.pairs.ContainsKey('launchoptions')) { $cur = ConvertFrom-VxVdfString ([string]$node.pairs['launchoptions'].value) }
        $new = ''
        if ($On) { $new = Merge-VxLaunchText $cur $Options @() } else { $new = Merge-VxLaunchText $cur @() $Options }
        if ($new -eq $cur.Trim()) { continue }
        $text2 = Set-VxVdfLaunchValue $dec.text $node $new
        if ($null -eq $text2) { continue }
        $newBytes = ConvertTo-VxTunerBytes $text2 $dec.encoding
        $k++
        $cid = 'steamlaunch'
        if ($k -gt 1) { $cid = 'steamlaunch' + $k }
        $bname = [string]$J.id + '-' + $cid + '.bin'
        [IO.File]::WriteAllBytes([IO.Path]::Combine($bdir, $bname), $f.bytes)
        Add-VxJournalEntry $J ([ordered]@{
                op = 'gamecfg'; path = $path; game = ''; config = $cid; label = ('Steam – Startoptionen von ' + [string]$Facts.name)
                session = $sid; backup = ($sid + '/' + $bname); sha256Before = $f.sha; sha256After = (Get-VxTunerSha256 $newBytes)
                readOnlyBefore = [bool]$f.readOnly; readOnlyAfter = [bool]$f.readOnly; keys = @(); before = $cur; after = $new; tweakId = 'game'
            })
        Save-VxTunerFile $fs $path $newBytes $null
        $chk = Read-VxTunerFile $fs $path
        $n2 = Read-VxVdfApp (ConvertFrom-VxTunerBytes $chk.bytes).text ([string]$Facts.steamApp)
        $got = ''
        if ($null -ne $n2 -and $n2.pairs.ContainsKey('launchoptions')) { $got = ConvertFrom-VxVdfString ([string]$n2.pairs['launchoptions'].value) }
        if ($got -ne $new) { throw 'Nach dem Schreiben steht in Steams Datei ein anderer Wert.' }
        $done++
    }
    return @{ files = $done; options = @($Options) }
}

# ================================================================== applying effects

function Invoke-VxBoostApplyTweak($J, $Eff, [bool]$On, $State) {
    $ctx = $global:VxCtx
    $t = Get-VxTweak ([string]$Eff.tweakId)
    if ($null -eq $t) { throw 'Unbekannter Tweak.' }
    $mode = 'revert'
    if ($On) { $mode = 'apply' }
    $before = ''
    try { $before = [string]$ctx.State.statuses[[string]$t.id] } catch { $before = '' }
    $r = Invoke-VxTweakChange $t $mode $J
    if ($null -ne $r.status) { $ctx.State.statuses[[string]$t.id] = $r.status }
    if (-not $r.ok) { throw ([string]$r.error) }
    if ($r.changed -gt 0) { foreach ($k in @('explorer', 'reboot', 'logoff')) { if ([string]$t.needs -eq $k) { Add-VxNeeds $k } } }
    return @{ before = $before }
}

# Writes one Gaming-Lab rule (rules.json) for the game from the selected session-* effects. Returns the state to remember.
function Set-VxBoostSessionRule($Facts, $Selected, $State) {
    $bd = Get-VxBoostData
    $rules = @(Get-VxLabRules)
    $exe = [string]$Facts.exe
    $mine = [string](Get-VxProp (Get-VxProp $State 'labRule') 'id' '')
    $existing = @($rules | Where-Object { ([string]$_.exe).ToLowerInvariant() -eq $exe.ToLowerInvariant() })[0]
    if ($null -ne $existing -and [string]$existing.id -ne $mine) { throw 'Du hast im Gaming Lab schon eine eigene Regel für dieses Spiel – VELOX lässt sie unangetastet.' }
    $rule = [ordered]@{ id = $(if ($mine) { $mine } else { New-VxRandomHex 4 }); exe = $exe; name = [string]$Facts.name; enabled = $true; power = $false; priority = 'none'; quiet = $false; apps = @(); timer = $false; purge = $false; purgeMB = 1024; x3d = $false }
    foreach ($d in @($Selected)) {
        $def = Get-VxBoostEffectDef ([string]$d.id)
        if ($null -eq $def -or $null -eq $def.rule) { continue }
        foreach ($k in @($def.rule.Keys)) {
            if ($k -eq 'apps') {
                $rule.apps = @(@($bd.appsSuggest) | Where-Object { -not (Test-VxLabBlockedApp ([string]$_.exe)) } | ForEach-Object { [ordered]@{ exe = [string]$_.exe; name = [string]$_.name; mode = [string]$_.mode } })
            } else { $rule[$k] = $def.rule[$k] }
        }
    }
    $list = New-Object System.Collections.ArrayList
    foreach ($r in $rules) { if (([string]$r.exe).ToLowerInvariant() -ne $exe.ToLowerInvariant()) { [void]$list.Add($r) } }
    [void]$list.Add($rule)
    $null = Set-VxLabRules $list.ToArray()
    return @{ id = [string]$rule.id; exe = $exe }
}

function Remove-VxBoostSessionRule($State) {
    $mine = [string](Get-VxProp (Get-VxProp $State 'labRule') 'id' '')
    if (-not $mine) { return $false }
    $rules = @(Get-VxLabRules)
    $keep = @($rules | Where-Object { [string]$_.id -ne $mine })
    if ($keep.Count -eq $rules.Count) { return $false }
    $null = Set-VxLabRules $keep
    return $true
}

# Applies (On) or takes back the settings-file part through the tuner (analysis -> knowledge-base plan -> apply / revert).
# The game must be closed. Returns @{ session; changes; waiting }.
function Invoke-VxBoostConfig($E, $Facts, [string]$Goal, [bool]$On, $State) {
    if ($On) {
        if (Test-VxGameRunning $E) { return @{ waiting = 'game-close'; changes = 0; session = '' } }
        $r = Invoke-VxTunerAnalyzeJob ([pscustomobject]@{ key = [string]$Facts.tunerKey; goal = $Goal; game = [pscustomobject]@{ id = [string]$Facts.id; name = [string]$Facts.name; path = [string]$Facts.path; source = [string]$Facts.source } })
        $s = Get-VxTunerSession ([string]$r.session.id)
        $schema = Get-VxTunerGame ([string]$s.schemaId)
        $parsed = New-VxTunerKbParsed $s $schema
        $plan = ConvertTo-VxTunerPlan $s $schema $parsed 'offline' 'Wissensbasis' @{} $true
        $plan['simulated'] = $false; $plan['usage'] = $null; $plan['fallback'] = $null; $plan['sent'] = ''; $plan['log'] = @()
        $s['plan'] = $plan; $s['provider'] = 'offline'; $s['status'] = 'planned'
        Add-VxTunerHistory $s ('Plan aus dem Spiele-Profil: {0} Änderungen' -f @($plan.changes).Count)
        Save-VxTunerSession $s
        $ids = @(@($plan.changes) | Where-Object { [string]$_.kind -eq 'file' } | ForEach-Object { [string]$_.id })
        if ($ids.Count -eq 0) { return @{ waiting = ''; changes = 0; session = [string]$s.id } }
        $a = Invoke-VxTunerApplyJob ([pscustomobject]@{ sessionId = [string]$s.id; changeIds = $ids })
        if (@($a.failed).Count -gt 0) { throw ([string]$a.failed[0].error) }
        return @{ waiting = ''; changes = @($a.applied).Count; session = [string]$s.id }
    }
    $sid = [string](Get-VxProp (Get-VxProp $State 'config') 'session' '')
    if (-not $sid) { return @{ waiting = ''; changes = 0; session = '' } }
    if (@(Get-VxBoostConfigActive $State).Count -eq 0) { return @{ waiting = ''; changes = 0; session = $sid } }
    if (Test-VxGameRunning $E) { return @{ waiting = 'game-close'; changes = 0; session = $sid } }
    $rv = Invoke-VxTunerRevertJob ([pscustomobject]@{ sessionId = $sid; all = $true })
    return @{ waiting = ''; changes = @($rv.reverted).Count; session = $sid }
}

# ================================================================== jobs

function ConvertTo-VxBoostToggles($Raw) {
    $h = @{}
    if ($null -eq $Raw) { return $h }
    if ($Raw -is [System.Collections.IDictionary]) { foreach ($k in @($Raw.Keys)) { $h[[string]$k] = [bool]$Raw[$k] } }
    else { foreach ($p in @($Raw.PSObject.Properties)) { $h[[string]$p.Name] = [bool]$p.Value } }
    $clean = @{}
    foreach ($k in @($h.Keys)) { if ($k -match '^[a-z0-9:.\-]{1,60}$') { $clean[$k] = $h[$k] } }
    return $clean
}

# Job game-profile { id, level?, effects?, goal? } (read-only): the boost profile of one game for this PC.
function Invoke-VxGameProfileJob($Params) {
    $id = [string](Get-VxProp $Params 'id' '')
    if (-not (Test-VxGameId $id)) { throw 'Ungültiges Spiel.' }
    Set-VxProgress 0.1 'Lese das Spiel und deinen PC …'
    $E = Get-VxGameEntryById $id
    if ($null -eq $E) { throw 'Dieses Spiel ist VELOX nicht bekannt – suche zuerst nach Spielen.' }
    $level = [string](Get-VxProp $Params 'level' '')
    $tog = $null
    if ($null -ne (Get-VxProp $Params 'effects')) { $tog = ConvertTo-VxBoostToggles (Get-VxProp $Params 'effects') }
    $dto = Get-VxBoostProfileDto $E $level $tog ([string](Get-VxProp $Params 'goal' ''))
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ profile = $dto }
}

# Job game-profile-apply { id, level: auto|custom|off, effects?: { id: bool }, goal? } (mutating). One restore-point
# policy, one journal for the Windows-level parts, the settings file through the tuner (own byte-exact backup),
# everything revertible. Effects that cannot run now (game is running) are reported as waiting, never as failed.
function Invoke-VxGameProfileApplyJob($Params) {
    $ctx = $global:VxCtx
    $id = [string](Get-VxProp $Params 'id' '')
    if (-not (Test-VxGameId $id)) { throw 'Ungültiges Spiel.' }
    $E = Get-VxGameEntryById $id
    if ($null -eq $E) { throw 'Dieses Spiel ist VELOX nicht bekannt – suche zuerst nach Spielen.' }
    $level = [string](Get-VxProp $Params 'level' 'auto')
    if (@('auto', 'custom', 'off') -notcontains $level) { throw 'Die Stufe „KI“ startest du mit der automatischen Optimierung.' }
    $state = Get-VxBoostGameState $id
    $goal = [string](Get-VxProp $Params 'goal' '')
    if (-not $goal) { $goal = [string]$state.goal }
    if ((Get-VxTunerGoalIds) -notcontains $goal) { $goal = 'balanced' }
    $toggles = @{}
    if ($level -eq 'custom') { if ($null -ne (Get-VxProp $Params 'effects')) { $toggles = ConvertTo-VxBoostToggles (Get-VxProp $Params 'effects') } else { foreach ($k in @($state.toggles.Keys)) { $toggles[$k] = [bool]$state.toggles[$k] } } }
    Set-VxProgress 0.05 'Prüfe das Spiel und deinen PC …'
    $dto = Get-VxBoostProfileDto $E $level $toggles $goal
    $eff = @($dto.effects)
    $facts = Get-VxBoostFacts $E
    $apply = @($eff | Where-Object { $_.selected -and -not $_.applied -and -not $_.na -and [string]$_.kind -ne 'advise' })
    $drop = @($eff | Where-Object { -not $_.selected -and $_.byVelox -and [string]$_.kind -ne 'advise' })
    $name = [string]$E.name
    $applied = New-Object System.Collections.ArrayList
    $reverted = New-Object System.Collections.ArrayList
    $failed = New-Object System.Collections.ArrayList
    $waiting = New-Object System.Collections.ArrayList
    $notes = New-Object System.Collections.ArrayList
    $backupId = $null
    if ($apply.Count -gt 0 -or $drop.Count -gt 0) {
        $J = New-VxJournal 'game' ('Spiele-Profil: ' + $name)
        Invoke-VxAutoRestorePoint ('Spiele-Profil: ' + $name) $J
        try {
            $n = 0
            $total = [double]($apply.Count + $drop.Count)
            # --- Windows level of the exe: priority / strong GPU / fullscreen optimisation (shared code with game-boost)
            $regIds = @('priority', 'gpu', 'fso')
            $reg = @{}
            foreach ($rid in $regIds) {
                $reg[$rid] = $null
                if (@($apply | Where-Object { [string]$_.id -eq $rid }).Count -gt 0) { $reg[$rid] = $true }
                elseif (@($drop | Where-Object { [string]$_.id -eq $rid }).Count -gt 0) { $reg[$rid] = $false }
            }
            if ($null -ne $reg.priority -or $null -ne $reg.gpu -or $null -ne $reg.fso) {
                Test-VxCancel
                Set-VxProgress 0.2 'Setze die Windows-Einstellungen für das Spiel …'
                $prev = @(@($ctx.Settings.games) | Where-Object { [string](Get-VxProp $_ 'path') -ieq [string]$facts.path })[0]
                $r = Set-VxGameWindowsJ $J ([string]$facts.path) $reg.priority $reg.gpu $reg.fso (Get-VxProp $prev 'saved')
                $null = Save-VxGameBoostSettings $name ([string]$facts.path) ([string]$facts.source) $r.saved
                foreach ($rid in $regIds) {
                    if ($null -eq $reg[$rid]) { continue }
                    $bad = @($r.errors | Where-Object { $_ -match $(if ($rid -eq 'priority') { 'Priorität' } elseif ($rid -eq 'gpu') { 'Grafikkarte' } else { 'Vollbild' }) })
                    if ($bad.Count -gt 0) { [void]$failed.Add([ordered]@{ id = $rid; error = [string]$bad[0] }); continue }
                    if ($reg[$rid]) { $state.applied[$rid] = @{ at = (Get-VxNowIso); journalId = $J.id }; [void]$applied.Add($rid) } else { $state.applied.Remove($rid); [void]$reverted.Add($rid) }
                }
            }
            # --- the other effects, one by one
            foreach ($d in @($apply + $drop)) {
                $eid = [string]$d.id
                if ($regIds -contains $eid -or $eid -like 'session-*') { continue }
                Test-VxCancel
                $n++
                Set-VxProgress (0.25 + 0.5 * $n / [math]::Max(1, $total)) ([string]$d.label)
                $on = [bool]$d.selected
                try {
                    switch ([string]$d.kind) {
                        'tweaks' {
                            $r = Invoke-VxBoostApplyTweak $J $d $on $state
                            if ($on) { $state.applied[$eid] = @{ at = (Get-VxNowIso); journalId = $J.id; before = $r.before }; [void]$applied.Add($eid) } else { $state.applied.Remove($eid); [void]$reverted.Add($eid) }
                        }
                        'qos' {
                            if ($on) {
                                $nm = New-VxNetQosJ $J ([string]$facts.exe) ([int]$d.params.dscp)
                                $state.applied[$eid] = @{ at = (Get-VxNowIso); journalId = $J.id; name = [string]$nm }; [void]$applied.Add($eid)
                            } else {
                                $nm = [string](Get-VxProp $state.applied[$eid] 'name' '')
                                if ($nm) { $null = Remove-VxNetQosJ $J $nm }
                                $state.applied.Remove($eid); [void]$reverted.Add($eid)
                            }
                        }
                        'launch' {
                            $opts = @(@($d.items) | ForEach-Object { [string]$_.text })
                            if ($on) {
                                if (-not $d.canApply) { [void]$notes.Add('Startoptionen: VELOX kann sie bei diesem Spiel nicht selbst eintragen – kopiere sie von Hand (siehe Liste).'); continue }
                                if (Test-VxSteamRunning) { [void]$waiting.Add([ordered]@{ id = $eid; why = 'steam-close'; text = 'Schließ Steam, dann trägt VELOX die Startoptionen ein.' }); continue }
                                $r = Set-VxBoostSteamLaunch $J $facts $opts $true
                                if ($r.files -gt 0) { $state.applied[$eid] = @{ at = (Get-VxNowIso); journalId = $J.id; options = $opts }; [void]$applied.Add($eid) } else { [void]$notes.Add('Startoptionen: Steam kennt dieses Spiel in keinem Konto – nichts eingetragen.') }
                            } else {
                                $o2 = @(Get-VxProp $state.applied[$eid] 'options' @())
                                if (Test-VxSteamRunning) { [void]$waiting.Add([ordered]@{ id = $eid; why = 'steam-close'; text = 'Schließ Steam, dann nimmt VELOX die Startoptionen wieder heraus.' }); continue }
                                if ($o2.Count -gt 0) { $null = Set-VxBoostSteamLaunch $J $facts ([string[]]$o2) $false }
                                $state.applied.Remove($eid); [void]$reverted.Add($eid)
                            }
                        }
                        'cache' {
                            if (Test-VxGameRunning $E) { [void]$waiting.Add([ordered]@{ id = $eid; why = 'game-close'; text = 'Schließ das Spiel, dann räumt VELOX den Shader-Cache auf.' }); continue }
                            $freed = 0L
                            foreach ($ci in @($d.items | Where-Object { $_.found })) {
                                $tw = New-VxBoostCacheTweak ('games.cache.' + [string]$ci.id) ([string]$ci.label) @($ci.paths)
                                $rr = Invoke-VxRunAction $tw $J @{ optIn = $true }
                                if ($rr.ok) { $freed += [long]$rr.freedBytes } else { [void]$notes.Add(([string]$ci.label + ': ' + [string]$rr.message)) }
                            }
                            [void]$applied.Add($eid)
                            $state['lastCache'] = @{ at = (Get-VxNowIso); freedBytes = $freed }
                            [void]$notes.Add(('Shader-Cache aufgeräumt ({0}). Die ersten Minuten im Spiel können dadurch etwas mehr ruckeln, bis der Cache neu aufgebaut ist.' -f (Format-VxBytes $freed)))
                            $state.toggles.Remove($eid)
                        }
                        'config' {
                            $r = Invoke-VxBoostConfig $E $facts $goal $on $state
                            if ($r.waiting) { [void]$waiting.Add([ordered]@{ id = $eid; why = [string]$r.waiting; text = 'Schließ das Spiel, dann ändert VELOX die Einstellungsdatei.' }); continue }
                            if ($on) {
                                $state['config'] = @{ session = [string]$r.session; goal = $goal; at = (Get-VxNowIso); changes = [int]$r.changes }
                                if ([int]$r.changes -gt 0) { $state.applied[$eid] = @{ at = (Get-VxNowIso); session = [string]$r.session }; [void]$applied.Add($eid) } else { [void]$notes.Add('Spiel-Einstellungen: es gab nichts zu ändern.') }
                            } else { $state.applied.Remove($eid); [void]$reverted.Add($eid) }
                        }
                    }
                } catch {
                    if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                    $m = Get-VxErrorText $_
                    Write-VxLog 'error' ([string]$d.label + ': ' + $m)
                    [void]$failed.Add([ordered]@{ id = $eid; error = $m })
                }
            }
            # --- one Gaming-Lab rule for everything that only holds while the game runs
            $sess = @($eff | Where-Object { [string]$_.id -like 'session-*' })
            $selSess = @($sess | Where-Object { $_.selected -and -not $_.na })
            $hadRule = [bool](Get-VxProp $state 'labRule')
            if ($selSess.Count -gt 0 -or ($hadRule -and @($sess | Where-Object { $_.byVelox }).Count -gt 0)) {
                Test-VxCancel
                Set-VxProgress 0.8 'Lege die Spielmodus-Regel an …'
                try {
                    if ($selSess.Count -gt 0) {
                        $lr = Set-VxBoostSessionRule $facts $selSess $state
                        $state['labRule'] = $lr
                        foreach ($d in $selSess) { if (-not $state.applied.ContainsKey([string]$d.id)) { [void]$applied.Add([string]$d.id) }; $state.applied[[string]$d.id] = @{ at = (Get-VxNowIso); rule = [string]$lr.id } }
                    }
                    foreach ($d in @($sess | Where-Object { -not $_.selected -and $_.byVelox })) { $state.applied.Remove([string]$d.id); [void]$reverted.Add([string]$d.id) }
                    if ($selSess.Count -eq 0) { $null = Remove-VxBoostSessionRule $state; $state.Remove('labRule') }
                } catch {
                    if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                    $m = Get-VxErrorText $_
                    Write-VxLog 'warn' ('Spielmodus-Regel: ' + $m)
                    [void]$failed.Add([ordered]@{ id = 'session'; error = $m })
                }
            }
        } finally {
            $backupId = Complete-VxJournal $J
            Save-VxState
            Save-VxSim
        }
    }
    $state.level = $(if ($level -eq 'off') { 'auto' } else { $level })
    $state.goal = $goal
    $state.toggles = $(if ($level -eq 'custom') { $toggles } else { @{} })
    $txt = ('{0} Wirkungen angewendet, {1} zurückgenommen' -f $applied.Count, $reverted.Count)
    if ($failed.Count -gt 0) { $txt += (', {0} fehlgeschlagen' -f $failed.Count) }
    if ($waiting.Count -gt 0) { $txt += (', {0} warten (Spiel/Steam schließen)' -f $waiting.Count) }
    Add-VxBoostHistory $state ((@{ auto = 'Auto'; custom = 'Angepasst'; off = 'Zurückgesetzt' })[$level] + ': ' + $txt)
    $state['waiting'] = $waiting.ToArray()
    Save-VxBoostGameState $id $state
    if ($applied.Count -gt 0) { Write-VxLog 'ok' ($name + ': ' + $txt + '. Starte das Spiel neu, damit alles wirkt.') } else { Write-VxLog 'info' ($name + ': ' + $txt + '.') }
    Set-VxProgress 1 'Fertig'
    $after = Get-VxBoostProfileDto $E $level $toggles $goal
    return [ordered]@{ ok = ($failed.Count -eq 0); applied = $applied.ToArray(); reverted = $reverted.ToArray(); failed = $failed.ToArray(); waiting = $waiting.ToArray(); notes = $notes.ToArray(); backupId = $backupId; profile = $after }
}

# ================================================================== measuring (Gaming Lab)

# Job game-bench { id, phase: before|after, seconds?, delay? }: PresentMon through the Gaming Lab; "after" compares with the
# stored "before" and says honestly when the difference is inside the noise.
function Invoke-VxGameBenchJob($Params) {
    $ctx = $global:VxCtx
    $id = [string](Get-VxProp $Params 'id' '')
    if (-not (Test-VxGameId $id)) { throw 'Ungültiges Spiel.' }
    $E = Get-VxGameEntryById $id
    if ($null -eq $E) { throw 'Dieses Spiel ist VELOX nicht bekannt.' }
    $phase = [string](Get-VxProp $Params 'phase' 'before')
    if (@('before', 'after') -notcontains $phase) { $phase = 'before' }
    $sec = [int](Get-VxProp $Params 'seconds' 30); if ($sec -lt 5) { $sec = 5 }; if ($sec -gt 120) { $sec = 120 }
    $delay = [int](Get-VxProp $Params 'delay' 10); if ($delay -lt 0) { $delay = 0 }; if ($delay -gt 30) { $delay = 30 }
    $state = Get-VxBoostGameState $id
    $bench = $state['bench']
    if ($null -eq $bench) { $bench = @{} }
    if ($phase -eq 'after' -and $null -eq $bench['before']) { throw 'Erst VORHER messen, dann Wirkungen anwenden, dann NACHHER messen.' }
    $facts = Get-VxBoostFacts $E
    $exe = [string]$facts.exe
    if ($facts.schemaId -eq 'fivem') { $exe = 'FiveM_GTAProcess.exe' }
    elseif ($facts.schemaId -eq 'minecraft') { $exe = 'javaw.exe' }
    $label = ('{0} {1}' -f $E.name, $(if ($phase -eq 'before') { 'Vorher' } else { 'Nachher' }))
    if ($label.Length -gt 40) { $label = $label.Substring(0, 40) }
    $tag = ('boost:{0}:{1}' -f $id, $phase)
    $bp = [ordered]@{ exe = $exe; name = [string]$E.name; gameId = $id; seconds = $sec; delay = $delay; label = $label; tag = $tag; source = 'boost' }
    $hasLab = [bool](Get-Command Invoke-VxLabBenchJob -ErrorAction SilentlyContinue)
    if (-not $hasLab) { throw 'Das Gaming Lab fehlt in dieser VELOX-Version – Messen geht hier nicht.' }
    # Testmodus: the Gaming Lab makes up frames - give it a plausible level for this state (tests set TestLabFps themselves)
    $restore = $false; $oldFps = $null; $oldSeed = $null
    if ($ctx.Simulate -and -not ($ctx.ContainsKey('TestLabFps') -and $null -ne $ctx.TestLabFps)) {
        $restore = $true
        $oldFps = Get-VxProp $ctx 'TestLabFps'; $oldSeed = Get-VxProp $ctx 'TestLabSeed'
        $cnt = @($state.applied.Keys | Where-Object { $_ -notlike 'session-*' }).Count
        $ctx.TestLabFps = [math]::Round(118.0 * (1 + 0.012 * $cnt), 1)
        $ctx.TestLabSeed = [int]((Get-VxShortHash ($id + $phase + $cnt)).GetHashCode() % 9000 + 1000)
        if ($ctx.TestLabSeed -lt 0) { $ctx.TestLabSeed = -$ctx.TestLabSeed }
    }
    $run = $null
    try { $run = (Invoke-VxLabBenchJob $bp).run } finally { if ($restore) { $ctx.TestLabFps = $oldFps; $ctx.TestLabSeed = $oldSeed } }
    $sum = ConvertTo-VxTunerRunSummary $run
    $result = [ordered]@{ run = $sum; compare = $null; phase = $phase }
    if ($phase -eq 'before') { $bench = @{ before = $sum; at = (Get-VxNowIso) } ; Add-VxBoostHistory $state ('VORHER gemessen: Ø {0} FPS' -f (Format-VxNumber ([double]$sum.avgFps) 1)) }
    else {
        $b = Get-VxLabRun ([string]$bench.before.id)
        if ($null -eq $b) { throw 'Die VORHER-Messung gibt es nicht mehr.' }
        $cmp = Compare-VxLabRuns $b $run
        $bench['after'] = $sum
        $bench['compare'] = @{ verdict = [string]$cmp.verdict; text = [string]$cmp.text; metrics = @($cmp.metrics); notes = @($cmp.notes) }
        $result.compare = $cmp
        Add-VxBoostHistory $state ('NACHHER gemessen: ' + [string]$cmp.text)
    }
    $state['bench'] = $bench
    Save-VxBoostGameState $id $state
    Set-VxProgress 1 'Fertig'
    return $result
}
