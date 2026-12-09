# VELOX - core/Tuner.ps1
# KI-Spiel-Tuner (docs/ARCHITECTURE.md section 7c): per-game tuning wizard. This file holds the data
# (data/tuner), the game-config file engine (xml / ini / vdf / kv / cfg / json - only value spans are
# replaced, every other byte stays), the desktop-user path resolution, the session + profile store,
# the jobs tuner-scan / tuner-analyze / tuner-apply / tuner-revert / tuner-bench, the /api/tuner/*
# routes and the restore hook for journal entries of op "gamecfg". The KI part (research, plan
# validation, decision) lives in core/TunerAi.ps1. Only function definitions.
#
# Safety: VELOX only edits the user settings file the game itself writes, only keys the game's
# schema in data/tuner/games/<id>.json lists, only values the schema allows, only while the game is
# closed, always journalled with a byte-exact backup. Never game binaries, never injected files.

# ================================================================== data (data/tuner)

function Get-VxTunerDataDir {
    $ctx = $global:VxCtx
    $d = [IO.Path]::Combine([string]$ctx.DataDir, 'tuner')
    if (-not [IO.Directory]::Exists($d)) { $d = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'tuner') }
    return $d
}

function Get-VxTunerTokens { return @('DOCUMENTS', 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'SAVEDGAMES', 'STEAM') }
function Get-VxTunerFormats { return @('xml', 'ini', 'vdf', 'kv', 'cfg', 'json') }
function Get-VxTunerGoalIds { return @('fps', 'balanced', 'quality', 'esport') }
function Get-VxTunerTierIds { return @('low', 'mid', 'high') }

# common.json + every games/*.json, keysFrom / presetsFrom resolved. Cached per runspace and folder.
function Get-VxTunerData([switch]$Fresh) {
    $dir = Get-VxTunerDataDir
    $c = $global:VxTunerDataCache
    if (-not $Fresh -and $null -ne $c -and $c.dir -eq $dir) { return $c }
    $common = Read-VxJsonFile ([IO.Path]::Combine($dir, 'common.json'))
    $games = [ordered]@{}
    $order = New-Object System.Collections.Generic.List[string]
    $gdir = [IO.Path]::Combine($dir, 'games')
    foreach ($f in @([IO.Directory]::GetFiles($gdir, '*.json') | Sort-Object)) {
        try {
            $g = ConvertTo-VxHashtable (Read-VxJsonFile $f)
            $g['_file'] = [IO.Path]::GetFileNameWithoutExtension($f)
            $games[[string]$g.id] = $g
            $order.Add([string]$g.id)
        } catch { Write-VxFileLog 'warn' ('Tuner-Daten unlesbar: ' + $f + ': ' + $_.Exception.Message) }
    }
    foreach ($id in $order) {
        $g = $games[$id]
        foreach ($cfg in @($g.configs)) {
            if ($null -eq $cfg) { continue }
            $from = [string](Get-VxProp $cfg 'keysFrom' '')
            if ($from -and -not $cfg.ContainsKey('keys')) {
                $p = $from.Split(':')
                $src = $games[$p[0]]
                if ($null -ne $src) {
                    foreach ($sc in @($src.configs)) { if ([string]$sc.id -eq $p[1]) { $cfg['keys'] = @($sc.keys); $cfg['_keysSources'] = @($src.sources) } }
                }
            }
        }
        $pf = [string](Get-VxProp $g 'presetsFrom' '')
        if ($pf -and $null -ne $games[$pf]) { $g['presets'] = $games[$pf].presets; $g['_presetSources'] = @($games[$pf].sources) }
    }
    # schema templates of whole game families (data/tuner/families, VELOX 4): a game of a known engine that has
    # no schema of its own gets the template of its family, with the project folder filled in
    $families = [ordered]@{}
    $fdir = [IO.Path]::Combine($dir, 'families')
    if ([IO.Directory]::Exists($fdir)) {
        foreach ($f in @([IO.Directory]::GetFiles($fdir, '*.json') | Sort-Object)) {
            try { $fam = ConvertTo-VxHashtable (Read-VxJsonFile $f); $fam['_file'] = [IO.Path]::GetFileNameWithoutExtension($f); $families[[string]$fam.id] = $fam } catch { Write-VxFileLog 'warn' ('Tuner-Familie unlesbar: ' + $f + ': ' + $_.Exception.Message) }
        }
    }
    $c = @{ dir = $dir; common = (ConvertTo-VxHashtable $common); games = $games; order = $order.ToArray(); families = $families }
    $global:VxTunerDataCache = $c
    return $c
}

function Get-VxTunerGame([string]$Id) {
    if (-not $Id) { return $null }
    # VELOX 4: "f-<family>-<game id>" = the schema template of the family for one detected game
    $m = [regex]::Match($Id, '^f-([a-z]+)-([a-f0-9]{10})$')
    if ($m.Success) { return (New-VxTunerFamilySchema $m.Groups[1].Value $m.Groups[2].Value) }
    return (Get-VxTunerData).games[$Id]
}

# The schema of a game of a known family: the family template (data/tuner/families/<family>.json) with the
# project folder(s) of that game in the settings path. $null when the family has no template or the game is not known.
function New-VxTunerFamilySchema([string]$Family, [string]$GameId) {
    $d = Get-VxTunerData
    $tpl = $d.families[$Family]
    if ($null -eq $tpl) { return $null }
    $k = (Get-VxGameKnown)[$GameId]
    if ($null -eq $k) { return $null }
    $projects = @(@($k.projects) | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^[A-Za-z0-9_][A-Za-z0-9_. -]{0,62}$' -and $_ -notmatch '\.\.' })
    if ($projects.Count -eq 0 -and [string]$k.project) { $projects = @([string]$k.project) }
    if ($projects.Count -eq 0) { return $null }
    return (ConvertTo-VxTunerFamilySchema $tpl $Family ('f-' + $Family + '-' + $GameId) ([string]$k.name) (Get-VxPathLeaf ([string]$k.path)) $projects)
}

function ConvertTo-VxTunerFamilySchema($Tpl, [string]$Family, [string]$Id, [string]$Name, [string]$Exe, [string[]]$Projects) {
    $paths = New-Object System.Collections.ArrayList
    foreach ($pr in $Projects) { foreach ($pp in @($Tpl.paths)) { [void]$paths.Add(([string]$pp).Replace('{project}', $pr)) } }
    if (-not $Name) { $Name = [string]$Tpl.name }
    $cfg = ConvertTo-VxHashtable (ConvertTo-VxJsonCopy $Tpl.config)
    $cfg['paths'] = $paths.ToArray()
    return @{
        id = $Id; name = $Name; fullName = $Name; mode = [string]$Tpl.mode; competitive = $false; antiCheat = [string]$Tpl.antiCheat
        family = $Family; template = $Family; match = @{ exe = @($Exe.ToLowerInvariant()); names = @(); sources = @() }
        processes = @($Exe); tweaks = @($Tpl.tweaks); note = [string]$Tpl.note; configs = @($cfg)
        presets = (ConvertTo-VxHashtable (ConvertTo-VxJsonCopy $Tpl.presets)); checklist = @($Tpl.checklist); launchOptions = @($Tpl.launchOptions); sources = @($Tpl.sources)
    }
}

# Deep copy through JSON (the template stays untouched when one game's paths are filled in).
function ConvertTo-VxJsonCopy($Object) { return (ConvertFrom-VxJsonText (ConvertTo-VxJson $Object)) }

# Every source a game may cite (its own + the ones of a keysFrom/presetsFrom game + common).
function Get-VxTunerSources($Game) {
    $d = Get-VxTunerData
    $map = [ordered]@{}
    foreach ($list in @(@(Get-VxProp $Game 'sources' @()), @(Get-VxProp $Game '_presetSources' @()), @($d.common.sources))) {
        foreach ($s in @($list)) { if ($null -ne $s -and -not $map.Contains([string]$s.id)) { $map[[string]$s.id] = $s } }
    }
    foreach ($cfg in @($Game.configs)) { foreach ($s in @(Get-VxProp $cfg '_keysSources' @())) { if ($null -ne $s -and -not $map.Contains([string]$s.id)) { $map[[string]$s.id] = $s } } }
    return $map
}

function Get-VxTunerKeyDef($Game, [string]$ConfigId, [string]$Key) {
    foreach ($cfg in @($Game.configs)) {
        if ($null -eq $cfg -or [string]$cfg.id -ne $ConfigId) { continue }
        foreach ($k in @($cfg.keys)) { if ($null -ne $k -and [string]$k.key -eq $Key) { return $k } }
    }
    return $null
}

# ------------------------------------------------------------------ values

# @{ ok; value (canonical text as the file writes it); reason }
function Test-VxTunerValue($Key, $Value) {
    $t = [string]$Key.type
    $v = ([string]$Value).Trim()
    if ($v.Length -gt 40 -or $v -match '["<>\r\n\\]') { return @{ ok = $false; value = $null; reason = 'ungültiges Zeichen' } }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    switch ($t) {
        'bool' {
            $on = $null
            if (@('true', '1', 'on', 'yes', 'an', 'ja') -contains $v.ToLowerInvariant()) { $on = $true }
            elseif (@('false', '0', 'off', 'no', 'aus', 'nein') -contains $v.ToLowerInvariant()) { $on = $false }
            if ($null -eq $on) { return @{ ok = $false; value = $null; reason = 'kein Ein/Aus-Wert' } }
            $style = [string](Get-VxProp $Key 'boolStyle' 'true/false')
            $pair = $style.Split('/')
            if ($on) { return @{ ok = $true; value = $pair[0]; reason = '' } }
            return @{ ok = $true; value = $pair[1]; reason = '' }
        }
        'enum' {
            foreach ($e in @($Key.values)) { if ([string]::Equals([string]$e.v, $v, [StringComparison]::OrdinalIgnoreCase)) { return @{ ok = $true; value = [string]$e.v; reason = '' } } }
            return @{ ok = $false; value = $null; reason = 'nicht erlaubter Wert' }
        }
        'int' {
            $d = 0.0
            if (-not [double]::TryParse($v, [Globalization.NumberStyles]::Float, $inv, [ref]$d) -or $d -ne [math]::Floor($d)) { return @{ ok = $false; value = $null; reason = 'keine ganze Zahl' } }
            $n = [long]$d
            if ($n -lt [double]$Key.min -or $n -gt [double]$Key.max) { return @{ ok = $false; value = $null; reason = ('außerhalb {0}–{1}' -f $Key.min, $Key.max) } }
            $mnz = Get-VxProp $Key 'minNonZero'
            if ($null -ne $mnz -and $n -ne 0 -and $n -lt [long]$mnz) { return @{ ok = $false; value = $null; reason = ('0 oder ab {0}' -f $mnz) } }
            return @{ ok = $true; value = $n.ToString($inv); reason = '' }
        }
        'number' {
            $d = 0.0
            if (-not [double]::TryParse($v, [Globalization.NumberStyles]::Float, $inv, [ref]$d) -or [double]::IsNaN($d) -or [double]::IsInfinity($d)) { return @{ ok = $false; value = $null; reason = 'keine Zahl' } }
            $role = [string](Get-VxProp $Key 'role' '')
            if (-not ($role -eq 'fpscap' -and $d -eq 0) -and ($d -lt [double]$Key.min -or $d -gt [double]$Key.max)) { return @{ ok = $false; value = $null; reason = ('außerhalb {0}–{1}' -f $Key.min, $Key.max) } }
            $dec = [int](Get-VxProp $Key 'decimals' 6)
            return @{ ok = $true; value = $d.ToString(('F' + $dec), $inv); reason = '' }
        }
    }
    return @{ ok = $false; value = $null; reason = 'unbekannter Typ' }
}

function Test-VxTunerSameValue($Key, $A, $B) {
    $x = Test-VxTunerValue $Key $A
    $y = Test-VxTunerValue $Key $B
    if ($x.ok -and $y.ok) {
        if (@('int', 'number') -contains [string]$Key.type) { return ([double]::Parse($x.value, [Globalization.CultureInfo]::InvariantCulture) -eq [double]::Parse($y.value, [Globalization.CultureInfo]::InvariantCulture)) }
        return ([string]$x.value -eq [string]$y.value)
    }
    return ([string]$A -eq [string]$B)
}

# Plain German label of a value ("Hoch", "An", "Unbegrenzt", "1,0").
function Get-VxTunerValueLabel($Key, $Value) {
    if ($null -eq $Value) { return 'nicht gesetzt' }
    $v = [string]$Value
    $t = [string]$Key.type
    $role = [string](Get-VxProp $Key 'role' '')
    if ($role -eq 'fpscap') {
        $u = [string](Get-VxProp $Key 'unlimited' '0')
        $d = 0.0
        if ([double]::TryParse($v, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) {
            if ($d -eq 0 -or $v -eq $u) { return 'Unbegrenzt' }
            return ((Format-VxNumber $d 0) + ' FPS')
        }
    }
    if ($t -eq 'enum') { foreach ($e in @($Key.values)) { if ([string]::Equals([string]$e.v, $v, [StringComparison]::OrdinalIgnoreCase)) { return [string]$e.label } } }
    if ($t -eq 'bool') {
        $r = Test-VxTunerValue $Key $v
        if ($r.ok) {
            $pair = ([string](Get-VxProp $Key 'boolStyle' 'true/false')).Split('/')
            if ($r.value -eq $pair[0]) { return 'An' }
            return 'Aus'
        }
    }
    if ($t -eq 'number') {
        $d = 0.0
        if ([double]::TryParse($v, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) {
            $dec = 2
            if ([double]$Key.max -gt 20) { $dec = 0 }
            $txt = Format-VxNumber $d $dec
            if ([string]$Key.label -match '%') { $txt += ' %' }
            return $txt
        }
    }
    return $v
}

# Cost rank of a value: higher = more expensive for the PC (enum values are listed cheapest first).
function Get-VxTunerCostRank($Key, $Value) {
    $t = [string]$Key.type
    $role = [string](Get-VxProp $Key 'role' '')
    $inv = [Globalization.CultureInfo]::InvariantCulture
    if ($t -eq 'enum') {
        $i = 0
        foreach ($e in @($Key.values)) { if ([string]::Equals([string]$e.v, [string]$Value, [StringComparison]::OrdinalIgnoreCase)) { return [double]$i }; $i++ }
        return -1.0
    }
    if ($t -eq 'bool') {
        $r = Test-VxTunerValue $Key $Value
        if (-not $r.ok) { return -1.0 }
        $on = ($r.value -eq ([string](Get-VxProp $Key 'boolStyle' 'true/false')).Split('/')[0])
        if ([bool](Get-VxProp $Key 'costOn' $true)) { return [double]([int]$on) }
        return [double]([int](-not $on))
    }
    $d = 0.0
    if (-not [double]::TryParse([string]$Value, [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return -1.0 }
    if ($role -eq 'fpscap') {
        $u = 0.0
        [void][double]::TryParse([string](Get-VxProp $Key 'unlimited' '0'), [Globalization.NumberStyles]::Float, $inv, [ref]$u)
        if ($d -eq 0 -or $d -eq $u) { return 100000.0 }
    }
    if ([bool](Get-VxProp $Key 'costHigh' $true)) { return $d }
    return (-1.0 * $d)
}

# ------------------------------------------------------------------ validation of data/tuner

function Test-VxTunerUrl([string]$Url) {
    return ($Url -match '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/[^\s"<>]*)?$' -and $Url.Length -le 300)
}

# Strict schema check of data/tuner. Returns German error strings (empty = ok).
function Test-VxTunerData {
    $errs = New-Object System.Collections.Generic.List[string]
    $d = Get-VxTunerData -Fresh
    $c = $d.common
    $goals = @(Get-VxTunerGoalIds)
    if (@($c.goals | ForEach-Object { [string]$_.id }) -join ',' -ne ($goals -join ',')) { $errs.Add('common.json: goals müssen fps, balanced, quality, esport sein') }
    if (@($c.tiers | ForEach-Object { [string]$_.id }) -join ',' -ne ((Get-VxTunerTierIds) -join ',')) { $errs.Add('common.json: tiers müssen low, mid, high sein') }
    $commonIds = @{}
    foreach ($s in @($c.sources)) {
        $commonIds[[string]$s.id] = $true
        if (-not (Test-VxTunerUrl ([string]$s.url))) { $errs.Add('common.json: Quelle ohne gültige https-Adresse: ' + $s.id) }
    }
    foreach ($w in @($c.windows)) {
        if (@('gpu', 'fso') -notcontains [string]$w.id) { $errs.Add('common.json: unbekanntes Windows-Element ' + $w.id) }
        foreach ($k in @('label', 'why', 'effect', 'tradeoff')) { if (-not [string](Get-VxProp $w $k '')) { $errs.Add(('common.json: windows.{0}.{1} fehlt' -f $w.id, $k)) } }
        foreach ($sid in @($w.sources)) { if (-not $commonIds.ContainsKey([string]$sid)) { $errs.Add('common.json: unbekannte Quelle ' + $sid) } }
    }
    $tokens = @(Get-VxTunerTokens)
    # the schema templates of the families are checked like a game (with a probe project folder), VELOX 4
    $checkList = New-Object System.Collections.ArrayList
    foreach ($id in @($d.order)) { [void]$checkList.Add($d.games[$id]) }
    foreach ($fid in @($d.families.Keys)) {
        $tpl = $d.families[$fid]
        $probe = ConvertTo-VxTunerFamilySchema $tpl ([string]$fid) ([string]$fid) '' 'probe.exe' @('Probe')
        $probe['_file'] = [string]$tpl._file
        $probe['_dir'] = 'families'
        [void]$checkList.Add($probe)
    }
    foreach ($g in $checkList) {
        $p = 'games/' + $g._file + '.json'
        if ($g.ContainsKey('_dir')) { $p = $g._dir + '/' + $g._file + '.json' }
        if ([string]$g.id -ne [string]$g._file) { $errs.Add($p + ': id passt nicht zum Dateinamen') }
        if ([string]$g.id -notmatch '^[a-z0-9]{2,20}$') { $errs.Add($p + ': ungültige id') }
        foreach ($k in @('name', 'fullName', 'antiCheat', 'note')) { if (-not [string](Get-VxProp $g $k '')) { $errs.Add($p + ': ' + $k + ' fehlt') } }
        if (-not $g.ContainsKey('_dir')) {
            $fam = [string](Get-VxProp $g 'family' '')
            if (-not $fam) { $errs.Add($p + ': family fehlt (Spiel-Familie, data/games/families.json)') }
            elseif ((Get-VxGameFamilyIds) -notcontains $fam) { $errs.Add($p + ': unbekannte Familie ' + $fam) }
        }
        if (@('files', 'guide') -notcontains [string]$g.mode) { $errs.Add($p + ': mode muss files oder guide sein') }
        if (@($g.processes).Count -eq 0) { $errs.Add($p + ': processes fehlt') }
        foreach ($pr in @($g.processes)) { if ([string]$pr -notmatch '^[A-Za-z0-9_ .*\-]+\.exe$') { $errs.Add($p + ': ungültiger Prozessname ' + $pr) } }
        if (@(Get-VxProp $g.match 'exe' @()).Count -eq 0) { $errs.Add($p + ': match.exe fehlt') }
        $srcMap = Get-VxTunerSources $g
        foreach ($s in @($g.sources)) {
            if (-not (Test-VxTunerUrl ([string]$s.url))) { $errs.Add($p + ': Quelle ohne gültige https-Adresse: ' + $s.id) }
            if (@('official', 'community') -notcontains [string]$s.kind) { $errs.Add($p + ': Quelle ' + $s.id + ': kind muss official oder community sein') }
            if (-not [string]$s.title -or -not [string]$s.about) { $errs.Add($p + ': Quelle ' + $s.id + ' ohne title/about') }
        }
        if (@($g.sources).Count -eq 0) { $errs.Add($p + ': keine Quellen') }
        $keyIndex = @{}
        if ([string]$g.mode -eq 'files' -and @($g.configs).Count -eq 0) { $errs.Add($p + ': mode files ohne configs') }
        if ([string]$g.mode -eq 'guide' -and @($g.configs).Count -gt 0) { $errs.Add($p + ': mode guide darf keine configs haben') }
        foreach ($cfg in @($g.configs)) {
            if ($null -eq $cfg) { continue }
            $cp = $p + ' config ' + $cfg.id
            if ((Get-VxTunerFormats) -notcontains [string]$cfg.format) { $errs.Add($cp + ': unbekanntes Format ' + $cfg.format) }
            foreach ($path in @($cfg.paths)) {
                $m = [regex]::Match([string]$path, '^%([A-Z]+)%\\')
                if (-not $m.Success -or $tokens -notcontains $m.Groups[1].Value) { $errs.Add($cp + ': Pfad muss mit einem bekannten %TOKEN%\ beginnen: ' + $path) }
                if ([string]$path -match '\.\.' -or [string]$path -match '/') { $errs.Add($cp + ': Pfad mit .. oder /: ' + $path) }
                if (([regex]::Matches([string]$path, '\*')).Count -gt 1) { $errs.Add($cp + ': höchstens ein * im Pfad') }
                if ((Get-VxPathLeaf ([string]$path)).Contains('*')) { $errs.Add($cp + ': * nur in einem Ordner, nicht im Dateinamen') }
            }
            $ro = Get-VxProp $cfg 'readOnly'
            if ($null -eq $ro -or $null -eq (Get-VxProp $ro 'allowed')) { $errs.Add($cp + ': readOnly.allowed fehlt') }
            elseif ([bool]$ro.allowed -and (-not [string]$ro.why -or @($ro.sources).Count -eq 0)) { $errs.Add($cp + ': readOnly erlaubt, aber ohne Begründung und Quelle') }
            foreach ($sid in @($cfg.sources) + @(Get-VxProp $ro 'sources' @())) { if ($sid -and -not $srcMap.Contains([string]$sid)) { $errs.Add($cp + ': unbekannte Quelle ' + $sid) } }
            if (@($cfg.keys).Count -eq 0) { $errs.Add($cp + ': keine keys') }
            foreach ($k in @($cfg.keys)) {
                $kp = $cp + ' key ' + $k.key
                $keyIndex[[string]$k.key] = $k
                $kn = [string]$k.key
                switch ([string]$cfg.format) {
                    'xml' { if ($kn -notmatch '^([A-Za-z_][A-Za-z0-9_]*/)?[A-Za-z_][A-Za-z0-9_]*$') { $errs.Add($kp + ': xml-Schlüssel muss Abschnitt/Element sein') } }
                    'ini' { if ($kn -notmatch '^[^|\[\]=]+\|[^|=\s]+$') { $errs.Add($kp + ': ini-Schlüssel muss Abschnitt|Name sein') } }
                    default { if ($kn -notmatch '^[A-Za-z0-9_.]+$') { $errs.Add($kp + ': ungültiger Schlüssel') } }
                }
                foreach ($f in @('label', 'group', 'effect', 'tradeoff')) { if (-not [string](Get-VxProp $k $f '')) { $errs.Add($kp + ': ' + $f + ' fehlt') } }
                if (@('bool', 'enum', 'int', 'number') -notcontains [string]$k.type) { $errs.Add($kp + ': unbekannter Typ ' + $k.type) }
                if ([string]$k.type -eq 'enum') {
                    $vals = @($k.values | ForEach-Object { [string]$_.v })
                    if ($vals.Count -lt 2) { $errs.Add($kp + ': enum braucht mindestens 2 Werte') }
                    if (@($vals | Select-Object -Unique).Count -ne $vals.Count) { $errs.Add($kp + ': doppelte enum-Werte') }
                    foreach ($e in @($k.values)) { if (-not [string]$e.label) { $errs.Add($kp + ': enum-Wert ohne label') } }
                }
                if (@('int', 'number') -contains [string]$k.type) {
                    if ($null -eq (Get-VxProp $k 'min') -or $null -eq (Get-VxProp $k 'max') -or [double]$k.min -ge [double]$k.max) { $errs.Add($kp + ': min/max fehlen oder falsch') }
                }
                if ([string]$k.type -eq 'bool' -and @('true/false', 'True/False', '1/0') -cnotcontains [string](Get-VxProp $k 'boolStyle' '')) { $errs.Add($kp + ': boolStyle muss true/false, True/False oder 1/0 sein') }
                foreach ($f in @('impact', 'suspect')) { $x = Get-VxProp $k $f; if ($null -eq $x -or [int]$x -lt 0 -or [int]$x -gt 3) { $errs.Add($kp + ': ' + $f + ' 0..3 fehlt') } }
                if (@($k.sources).Count -eq 0) { $errs.Add($kp + ': keine Quelle') }
                foreach ($sid in @($k.sources)) { if (-not $srcMap.Contains([string]$sid)) { $errs.Add($kp + ': unbekannte Quelle ' + $sid) } }
            }
        }
        $presets = Get-VxProp $g 'presets'
        if ([string]$g.mode -eq 'files' -and ($null -eq $presets -or @($presets.Keys).Count -eq 0)) { $errs.Add($p + ': presets fehlen') }
        if ($null -ne $presets) {
            foreach ($goal in @($presets.Keys)) {
                if ($goals -notcontains [string]$goal) { $errs.Add($p + ': unbekanntes Ziel ' + $goal); continue }
                if ($goal -eq 'esport' -and -not [bool]$g.competitive) { $errs.Add($p + ': esport-Preset nur für Wettkampf-Spiele') }
                foreach ($tier in @(Get-VxTunerTierIds)) {
                    $map = Get-VxProp $presets[$goal] $tier
                    if ($null -eq $map) { $errs.Add(('{0}: preset {1}/{2} fehlt' -f $p, $goal, $tier)); continue }
                    foreach ($kk in @($map.Keys)) {
                        $kd = $keyIndex[[string]$kk]
                        if ($null -eq $kd) { $errs.Add(('{0}: preset {1}/{2}: unbekannter Schlüssel {3}' -f $p, $goal, $tier, $kk)); continue }
                        $val = [string]$map[$kk]
                        if ($val -eq '$target' -or $val -eq '$unlimited') {
                            if ([string](Get-VxProp $kd 'role' '') -ne 'fpscap') { $errs.Add(('{0}: {1} ist nur bei FPS-Grenzen erlaubt ({2})' -f $p, $val, $kk)) }
                            continue
                        }
                        $r = Test-VxTunerValue $kd $val
                        if (-not $r.ok) { $errs.Add(('{0}: preset {1}/{2}: {3}={4} {5}' -f $p, $goal, $tier, $kk, $val, $r.reason)) }
                    }
                }
            }
        }
        if ([bool]$g.competitive -and [string]$g.mode -eq 'files' -and $null -ne $presets -and -not $presets.ContainsKey('esport')) { $errs.Add($p + ': Wettkampf-Spiel ohne esport-Preset') }
        foreach ($ci in @($g.checklist)) {
            if (-not [string]$ci.id -or -not [string]$ci.text) { $errs.Add($p + ': Checklisten-Eintrag ohne id/text') }
            foreach ($gl in @($ci.goals)) { if ($goals -notcontains [string]$gl) { $errs.Add($p + ': Checkliste mit unbekanntem Ziel ' + $gl) } }
        }
        foreach ($lo in @($g.launchOptions)) {
            if (-not (Test-VxTunerLaunchText ([string]$lo.text))) { $errs.Add($p + ': ungültige Startoption ' + $lo.text) }
            if (-not [string]$lo.why -or -not [string]$lo.where) { $errs.Add($p + ': Startoption ohne why/where') }
        }
        foreach ($tw in @($g.tweaks)) { if ([string]$tw -notmatch '^[a-z0-9]+(\.[a-z0-9-]+)+$') { $errs.Add($p + ': ungültige Tweak-ID ' + $tw) } }
    }
    foreach ($must in @('gta5', 'fivem', 'fortnite', 'valorant', 'cs2', 'minecraft', 'apex', 'rocketleague', 'r6siege', 'lol', 'overwatch2', 'cod', 'rust', 'roblox')) {
        if (-not $d.games.Contains($must)) { $errs.Add('Spiel fehlt: ' + $must) }
    }
    return $errs.ToArray()
}

function Test-VxTunerLaunchText([string]$Text) {
    return ($Text -match '^[+\-][A-Za-z0-9_]+( [A-Za-z0-9_.+\-=:]+){0,4}$' -and $Text.Length -le 80)
}

# ================================================================== file engine (pure text functions)

# Value spans of the given keys: key -> @{ start; length; value; quoted }. Only the value text is
# ever replaced, so every other byte (comments, order, line endings, spacing) stays as it is.
function Find-VxTunerSpans([string]$Text, [string]$Format, [string[]]$Keys) {
    $out = @{}
    $ic = [StringComparison]::OrdinalIgnoreCase
    switch ($Format) {
        'xml' {
            foreach ($k in $Keys) {
                $sec = ''; $el = $k
                $i = $k.IndexOf('/')
                if ($i -gt 0) { $sec = $k.Substring(0, $i); $el = $k.Substring($i + 1) }
                $from = 0; $to = $Text.Length
                if ($sec) {
                    $ms = [regex]::Match($Text, '<' + [regex]::Escape($sec) + '(\s[^>]*)?>')
                    if (-not $ms.Success) { continue }
                    $from = $ms.Index + $ms.Length
                    $me = [regex]::Match($Text.Substring($from), '</' + [regex]::Escape($sec) + '\s*>')
                    if (-not $me.Success) { continue }
                    $to = $from + $me.Index
                }
                $m = [regex]::Match($Text.Substring($from, $to - $from), '<' + [regex]::Escape($el) + '\s+value="([^"]*)"\s*/>')
                if ($m.Success) { $out[$k] = @{ start = $from + $m.Groups[1].Index; length = $m.Groups[1].Length; value = $m.Groups[1].Value; quoted = $false } }
            }
        }
        'vdf' {
            $want = @{}
            foreach ($k in $Keys) { $want[$k.ToLowerInvariant()] = $k }
            foreach ($m in [regex]::Matches($Text, '"([^"\r\n]+)"[ \t]+"([^"\r\n]*)"')) {
                $lk = $m.Groups[1].Value.ToLowerInvariant()
                if ($want.ContainsKey($lk) -and -not $out.ContainsKey($want[$lk])) { $out[$want[$lk]] = @{ start = $m.Groups[2].Index; length = $m.Groups[2].Length; value = $m.Groups[2].Value; quoted = $false } }
            }
        }
        'json' {
            foreach ($k in $Keys) {
                $leaf = $k.Split('.')[-1]
                $ms = [regex]::Matches($Text, '"' + [regex]::Escape($leaf) + '"\s*:\s*("(?:[^"\\\r\n]|\\.)*"|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|true|false|null)')
                if ($ms.Count -ne 1) { continue }
                $g = $ms[0].Groups[1]
                $q = $g.Value.StartsWith('"')
                $val = $g.Value; $st = $g.Index; $len = $g.Length
                if ($q) { $val = $val.Substring(1, $val.Length - 2); $st++; $len -= 2 }
                $out[$k] = @{ start = $st; length = $len; value = $val; quoted = $false }
            }
        }
        default {
            # line formats: ini (Section|Key = value), kv (key:value), cfg (key "value")
            $want = @{}
            foreach ($k in $Keys) { $want[$k.ToLowerInvariant()] = $k }
            $section = ''
            foreach ($m in [regex]::Matches($Text, '[^\r\n]*')) {
                if ($m.Length -eq 0) { continue }
                $line = $m.Value
                $name = $null; $vg = $null
                if ($Format -eq 'ini') {
                    $sm = [regex]::Match($line, '^\s*\[([^\]]+)\]\s*$')
                    if ($sm.Success) { $section = $sm.Groups[1].Value.Trim(); continue }
                    $km = [regex]::Match($line, '^\s*([^=;#\s][^=]*?)\s*=(.*)$')
                    if (-not $km.Success) { continue }
                    $name = $section + '|' + $km.Groups[1].Value
                    $vg = $km.Groups[2]
                } elseif ($Format -eq 'kv') {
                    $km = [regex]::Match($line, '^([^:\s][^:]*):(.*)$')
                    if (-not $km.Success) { continue }
                    $name = $km.Groups[1].Value; $vg = $km.Groups[2]
                } elseif ($Format -eq 'cfg') {
                    $km = [regex]::Match($line, '^\s*([A-Za-z0-9_.]+)[ \t]+(.*)$')
                    if (-not $km.Success) { continue }
                    $name = $km.Groups[1].Value; $vg = $km.Groups[2]
                }
                $lk = $name.ToLowerInvariant()
                if (-not $want.ContainsKey($lk) -or $out.ContainsKey($want[$lk])) { continue }
                $raw = $vg.Value
                $lead = $raw.Length - $raw.TrimStart().Length
                $trim = $raw.Trim()
                $st = $m.Index + $vg.Index + $lead
                $len = $trim.Length
                $q = $false
                if ($trim.Length -ge 2 -and $trim.StartsWith('"') -and $trim.EndsWith('"')) { $q = $true; $trim = $trim.Substring(1, $trim.Length - 2); $st++; $len -= 2 }
                $out[$want[$lk]] = @{ start = $st; length = $len; value = $trim; quoted = $q }
            }
        }
    }
    $null = $ic
    return $out
}

function Read-VxTunerTextValues([string]$Text, [string]$Format, [string[]]$Keys) {
    $r = @{}
    $sp = Find-VxTunerSpans $Text $Format $Keys
    foreach ($k in @($sp.Keys)) { $r[$k] = [string]$sp[$k].value }
    return $r
}

# Replaces the values of $Changes (key -> new value text). Returns @{ text; applied; missing }.
function Set-VxTunerTextValues([string]$Text, [string]$Format, [hashtable]$Changes) {
    $keys = [string[]]@($Changes.Keys)
    $sp = Find-VxTunerSpans $Text $Format $keys
    $applied = New-Object System.Collections.Generic.List[string]
    $missing = New-Object System.Collections.Generic.List[string]
    $list = New-Object System.Collections.ArrayList
    foreach ($k in $keys) {
        if (-not $sp.ContainsKey($k)) { $missing.Add($k); continue }
        [void]$list.Add(@{ key = $k; span = $sp[$k]; value = [string]$Changes[$k] })
        $applied.Add($k)
    }
    $sb = New-Object System.Text.StringBuilder($Text)
    foreach ($x in @($list | Sort-Object -Property @{ Expression = { $_.span.start } } -Descending)) {
        [void]$sb.Remove([int]$x.span.start, [int]$x.span.length)
        [void]$sb.Insert([int]$x.span.start, $x.value)
    }
    return @{ text = $sb.ToString(); applied = $applied.ToArray(); missing = $missing.ToArray() }
}

# Bytes -> @{ text; encoding; ok }. ok = $false when the text would not survive a round trip
# byte-exactly (then VELOX does not edit the file).
function ConvertFrom-VxTunerBytes([byte[]]$Bytes) {
    $enc = New-Object System.Text.UTF8Encoding($false, $true)
    $kind = 'utf8'
    $skip = 0
    if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) { $kind = 'utf8bom'; $skip = 3 }
    elseif ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) { $kind = 'utf16le'; $skip = 2; $enc = New-Object System.Text.UnicodeEncoding($false, $false, $true) }
    elseif ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) { $kind = 'utf16be'; $skip = 2; $enc = New-Object System.Text.UnicodeEncoding($true, $false, $true) }
    $text = $null
    try { $text = $enc.GetString($Bytes, $skip, $Bytes.Length - $skip) } catch { return @{ ok = $false; text = $null; encoding = $kind } }
    $back = ConvertTo-VxTunerBytes $text $kind
    $same = ($back.Length -eq $Bytes.Length)
    if ($same) { for ($i = 0; $i -lt $back.Length; $i++) { if ($back[$i] -ne $Bytes[$i]) { $same = $false; break } } }
    return @{ ok = $same; text = $text; encoding = $kind }
}

function ConvertTo-VxTunerBytes([string]$Text, [string]$Kind) {
    switch ($Kind) {
        'utf8bom' { $b = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Text); return [byte[]](@(0xEF, 0xBB, 0xBF) + $b) }
        'utf16le' { $b = (New-Object System.Text.UnicodeEncoding($false, $false)).GetBytes($Text); return [byte[]](@(0xFF, 0xFE) + $b) }
        'utf16be' { $b = (New-Object System.Text.UnicodeEncoding($true, $false)).GetBytes($Text); return [byte[]](@(0xFE, 0xFF) + $b) }
    }
    return [byte[]](New-Object System.Text.UTF8Encoding($false)).GetBytes($Text)
}

function Get-VxTunerSha256([byte[]]$Bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return (([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant()) } finally { $sha.Dispose() }
}

# ================================================================== the PC the tuner looks at

# Where game config files are read and written:
#   real     - Windows, real mode: the desktop user's real folders
#   overlay  - Windows Testmodus: reads the real files, writes go to <dataRoot>\tuner-sim\overlay
#   fixture  - off Windows (tests) or Testmodus with VELOX_TUNER_FIXTURE: a copy of the fake PC
#              tests/fixtures/tuner/pc in <dataRoot>\tuner-sim\pc (reads AND writes happen there)
function Get-VxTunerFs {
    $ctx = $global:VxCtx
    $src = $null
    if ($ctx.ContainsKey('TunerFixture') -and $ctx.TunerFixture) { $src = [string]$ctx.TunerFixture }
    elseif ($ctx.Simulate -and [Environment]::GetEnvironmentVariable('VELOX_TUNER_FIXTURE')) { $src = [string][Environment]::GetEnvironmentVariable('VELOX_TUNER_FIXTURE') }
    elseif (-not $ctx.Windows) { $src = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'tests'), 'fixtures'), 'tuner'), 'pc') }
    $simDir = Get-VxDataPath 'tuner-sim'
    if ($src) {
        $root = [IO.Path]::Combine($simDir, 'pc')
        $sys = [IO.Path]::Combine($root, 'system.json')
        if (-not [IO.File]::Exists($sys) -and [IO.File]::Exists([IO.Path]::Combine($src, 'system.json'))) { Copy-VxTunerTree $src $root }
        $folders = @{}
        $running = @()
        if ([IO.File]::Exists($sys)) {
            $j = Read-VxJsonFile $sys
            foreach ($p in $j.folders.PSObject.Properties) { $folders[$p.Name] = [string]$p.Value }
            $running = @(Get-VxProp $j 'running' @())
        }
        return @{ mode = 'fixture'; root = $root; folders = $folders; running = $running }
    }
    $f = Get-VxTunerUserFolders
    if ($ctx.Simulate) { return @{ mode = 'overlay'; root = [IO.Path]::Combine($simDir, 'overlay'); folders = $f; running = $null } }
    return @{ mode = 'real'; root = $null; folders = $f; running = $null }
}

function Copy-VxTunerTree([string]$From, [string]$To) {
    [void][IO.Directory]::CreateDirectory($To)
    foreach ($d in [IO.Directory]::GetDirectories($From)) { Copy-VxTunerTree $d ([IO.Path]::Combine($To, [IO.Path]::GetFileName($d))) }
    foreach ($f in [IO.Directory]::GetFiles($From)) {
        $n = [IO.Path]::GetFileName($f)
        if ($n -eq '.gitattributes') { continue }
        [IO.File]::Copy($f, [IO.Path]::Combine($To, $n), $true)
    }
}

# The desktop user's folders (VELOX runs elevated, maybe as another account - see Get-VxDesktopUser).
function Get-VxTunerUserFolders {
    $prof = [string](Get-VxUserFolder 'profile')
    $usf = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $read = {
        param([string]$name, [string]$fallback)
        try {
            $v = Get-VxRegValue $usf $name
            if ($v.exists -and [string]$v.value) { return (Expand-VxUserPath ([string]$v.value)) }
        } catch { $null = $_ }
        return $fallback
    }
    $docs = & $read 'Personal' ([IO.Path]::Combine($prof, 'Documents'))
    $saved = & $read '{4C5C32FF-BB9D-43b0-B5B4-2D72E54EAAA4}' ([IO.Path]::Combine($prof, 'Saved Games'))
    $steam = ''
    try {
        $s = Get-VxRegValue 'HKCU\Software\Valve\Steam' 'SteamPath'
        if ($s.exists -and [string]$s.value) { $steam = ConvertTo-VxWinPath ([string]$s.value) }
        if (-not $steam) {
            $s2 = Get-VxRegValue 'HKLM\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath'
            if ($s2.exists) { $steam = ConvertTo-VxWinPath ([string]$s2.value) }
        }
    } catch { $null = $_ }
    return @{ profile = $prof; documents = $docs; savedGames = $saved; appData = [string](Get-VxUserFolder 'appData'); localAppData = [string](Get-VxUserFolder 'localAppData'); steam = $steam }
}

# Windows path -> path on disk for this tuner file system.
function Get-VxTunerDiskPath($Fs, [string]$WinPath, [switch]$Write) {
    if ($Fs.mode -eq 'fixture') { return (Resolve-VxGamePath @{ Root = $Fs.root } $WinPath) }
    if ($Fs.mode -eq 'overlay') {
        $o = [IO.Path]::Combine($Fs.root, ((Get-VxShortHash $WinPath.ToLowerInvariant()) + '-' + (Get-VxPathLeaf $WinPath)))
        if ($Write -or [IO.File]::Exists($o)) { return $o }
    }
    return $WinPath
}

function Expand-VxTunerToken($Fs, [string]$Pattern) {
    $map = @{ DOCUMENTS = 'documents'; APPDATA = 'appData'; LOCALAPPDATA = 'localAppData'; USERPROFILE = 'profile'; SAVEDGAMES = 'savedGames'; STEAM = 'steam' }
    $m = [regex]::Match($Pattern, '^%([A-Z]+)%\\(.*)$')
    if (-not $m.Success -or -not $map.ContainsKey($m.Groups[1].Value)) { return $null }
    $base = [string]$Fs.folders[$map[$m.Groups[1].Value]]
    if (-not $base) { return $null }
    return ($base.TrimEnd('\') + '\' + $m.Groups[2].Value)
}

# Existing files for a schema path (newest first). One * segment = every folder at that level.
function Resolve-VxTunerConfigFiles($Fs, [string]$Pattern) {
    $p = Expand-VxTunerToken $Fs $Pattern
    if (-not $p) { return @() }
    $cands = New-Object System.Collections.Generic.List[string]
    $segs = $p.Split('\')
    $wi = -1
    for ($i = 0; $i -lt $segs.Count; $i++) { if ($segs[$i].Contains('*')) { $wi = $i; break } }
    if ($wi -lt 0) { $cands.Add($p) }
    else {
        $parent = ($segs[0..($wi - 1)] -join '\')
        $rest = ''
        if ($wi + 1 -lt $segs.Count) { $rest = ($segs[($wi + 1)..($segs.Count - 1)] -join '\') }
        $disk = Get-VxTunerDiskPath $Fs $parent
        if ($Fs.mode -eq 'overlay') { $disk = $parent }
        try {
            if ($disk -and [IO.Directory]::Exists($disk)) {
                foreach ($d in [IO.Directory]::GetDirectories($disk)) {
                    $n = [IO.Path]::GetFileName($d)
                    if ($n -like $segs[$wi]) { $cands.Add($parent + '\' + $n + '\' + $rest) }
                }
            }
        } catch { $null = $_ }
    }
    $found = New-Object System.Collections.ArrayList
    foreach ($c in $cands) {
        $d = Get-VxTunerDiskPath $Fs $c
        try { if ($d -and [IO.File]::Exists($d)) { [void]$found.Add(@{ path = $c; t = [IO.File]::GetLastWriteTimeUtc($d) }) } } catch { $null = $_ }
    }
    return @($found | Sort-Object -Property @{ Expression = { $_.t } } -Descending | ForEach-Object { [string]$_.path })
}

function Read-VxTunerFile($Fs, [string]$WinPath) {
    $d = Get-VxTunerDiskPath $Fs $WinPath
    $fi = New-Object IO.FileInfo($d)
    if (-not $fi.Exists) { return $null }
    if ($fi.Length -gt 4MB) { throw 'Die Einstellungsdatei ist ungewöhnlich groß – VELOX fasst sie nicht an.' }
    $bytes = [IO.File]::ReadAllBytes($d)
    $ro = (($fi.Attributes -band [IO.FileAttributes]::ReadOnly) -ne 0)
    if ($Fs.mode -eq 'overlay') { $meta = Get-VxTunerOverlayMeta $Fs; if ($meta.ContainsKey($WinPath.ToLowerInvariant())) { $ro = [bool]$meta[$WinPath.ToLowerInvariant()] } }
    return @{ bytes = $bytes; readOnly = $ro; sha = (Get-VxTunerSha256 $bytes); disk = $d }
}

function Get-VxTunerOverlayMeta($Fs) {
    $f = [IO.Path]::Combine($Fs.root, 'readonly.json')
    if ([IO.File]::Exists($f)) { try { return (ConvertTo-VxHashtable (Read-VxJsonFile $f)) } catch { $null = $_ } }
    return @{}
}

# Refuses a folder that is (or sits below) a junction / symbolic link pointing somewhere else: the
# elevated VELOX must never write through a link a normal user planted in their profile.
function Test-VxTunerSafeDir($Fs, [string]$Dir) {
    if ($Fs.mode -ne 'real') {
        $p = $Dir
        while ($p) {
            try { $di = New-Object IO.DirectoryInfo($p); if ($di.Exists -and (($di.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) { return $false } } catch { return $false }
            $parent = [IO.Path]::GetDirectoryName($p)
            if (-not $parent -or $parent -eq $p -or $parent.Length -lt [string]$Fs.root.Length) { break }
            $p = $parent
        }
        return $true
    }
    if (-not (Initialize-VxSafeFs)) { return $false }
    try {
        $final = [string][VeloxNative.SafeFs]::FinalPath($Dir)
        if (-not $final) { return $false }
        if ($final.StartsWith('\\?\UNC\')) { $final = '\\' + $final.Substring(8) }
        elseif ($final.StartsWith('\\?\')) { $final = $final.Substring(4) }
        return [string]::Equals($final.TrimEnd('\'), ([IO.Path]::GetFullPath($Dir)).TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

# Writes the file as a new file next to it and swaps it in (never writes through a hard link).
# $ReadOnly: $true / $false = set / clear the attribute afterwards, $null = keep the previous state.
function Save-VxTunerFile($Fs, [string]$WinPath, [byte[]]$Bytes, $ReadOnly = $null) {
    $d = Get-VxTunerDiskPath $Fs $WinPath -Write
    $dir = [IO.Path]::GetDirectoryName($d)
    if (-not [IO.Directory]::Exists($dir)) {
        if ($Fs.mode -eq 'overlay') { [void][IO.Directory]::CreateDirectory($dir) } else { throw 'Der Ordner der Einstellungsdatei fehlt.' }
    }
    if (-not (Test-VxTunerSafeDir $Fs $dir)) { throw 'Der Ordner der Einstellungsdatei ist eine Verknüpfung auf einen anderen Ort – VELOX schreibt dort aus Sicherheitsgründen nicht.' }
    $was = $false
    if ([IO.File]::Exists($d)) { $was = (([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReadOnly) -ne 0) }
    if ($Fs.mode -eq 'overlay') { $meta = Get-VxTunerOverlayMeta $Fs; if ($meta.ContainsKey($WinPath.ToLowerInvariant())) { $was = [bool]$meta[$WinPath.ToLowerInvariant()] } }
    $tmp = [IO.Path]::Combine($dir, ('.velox-' + (New-VxRandomHex 4) + '.tmp'))
    [IO.File]::WriteAllBytes($tmp, $Bytes)
    try {
        if ([IO.File]::Exists($d)) {
            [IO.File]::SetAttributes($d, ([IO.File]::GetAttributes($d) -band (-bnot [IO.FileAttributes]::ReadOnly)))
            [IO.File]::Delete($d)
        }
        [IO.File]::Move($tmp, $d)
    } finally { if ([IO.File]::Exists($tmp)) { try { [IO.File]::Delete($tmp) } catch { $null = $_ } } }
    $want = $was
    if ($null -ne $ReadOnly) { $want = [bool]$ReadOnly }
    if ($Fs.mode -eq 'overlay') {
        $meta = Get-VxTunerOverlayMeta $Fs
        $meta[$WinPath.ToLowerInvariant()] = $want
        Write-VxJsonFile -Path ([IO.Path]::Combine($Fs.root, 'readonly.json')) -InputObject $meta
    } elseif ($want) { [IO.File]::SetAttributes($d, ([IO.File]::GetAttributes($d) -bor [IO.FileAttributes]::ReadOnly)) }
    $back = [IO.File]::ReadAllBytes($d)
    if ((Get-VxTunerSha256 $back) -ne (Get-VxTunerSha256 $Bytes)) { throw 'Die Einstellungsdatei konnte nicht vollständig geschrieben werden.' }
}

# Processes of the game that run right now (exe names, * allowed). Fixture: system.json "running",
# plus $VxCtx.TunerRunning (tests).
function Get-VxTunerRunning($Game) {
    $ctx = $global:VxCtx
    $fs = Get-VxTunerFs
    $names = New-Object System.Collections.Generic.List[string]
    if ($fs.mode -eq 'fixture') {
        foreach ($n in @($fs.running)) { $names.Add([string]$n) }
        if ($ctx.ContainsKey('TunerRunning') -and $null -ne $ctx.TunerRunning) { foreach ($n in @($ctx.TunerRunning)) { $names.Add([string]$n) } }
    } else {
        foreach ($p in @([Diagnostics.Process]::GetProcesses())) { try { $names.Add($p.ProcessName + '.exe') } catch { $null = $_ } finally { $p.Dispose() } }
    }
    $hit = New-Object System.Collections.Generic.List[string]
    foreach ($n in $names) {
        foreach ($pat in @($Game.processes)) {
            if ($n -like [string]$pat -and -not $hit.Contains($n)) { $hit.Add($n) }
        }
    }
    return $hit.ToArray()
}

# ================================================================== hardware

function Get-VxTunerHardware($Prof) {
    $gpus = @(Get-VxProp $Prof 'gpus' @())
    $best = $null
    foreach ($g in $gpus) { if ($null -eq $best -or [double](Get-VxProp $g 'vramGB' 0) -gt [double](Get-VxProp $best 'vramGB' 0)) { $best = $g } }
    $vram = [double](Get-VxProp $best 'vramGB' 0)
    $vendor = [string](Get-VxProp $best 'vendor' '')
    $tier = 'high'
    if ($vram -lt 4 -or ($vendor -eq 'intel' -and $vram -lt 6)) { $tier = 'low' }
    elseif ($vram -lt 8) { $tier = 'mid' }
    $disp = Get-VxProp $Prof 'display'
    $hz = [int](Get-VxProp $disp 'maxHz' 0)
    if ($hz -le 0) { $hz = [int](Get-VxProp $disp 'currentHz' 60) }
    if ($hz -le 0) { $hz = 60 }
    $cpu = Get-VxProp $Prof 'cpu'
    $os = Get-VxProp $Prof 'os'
    $ram = Get-VxProp $Prof 'ram'
    return [ordered]@{
        cpu = [string](Get-VxProp $cpu 'name' ''); cores = [int](Get-VxProp $cpu 'cores' 0); threads = [int](Get-VxProp $cpu 'threads' 0)
        gpu = [string](Get-VxProp $best 'name' ''); gpuVendor = $vendor; vramGB = $vram; gpuCount = $gpus.Count
        ramGB = [double](Get-VxProp $ram 'totalGB' 0); os = ('{0} {1}' -f (Get-VxProp $os 'caption' 'Windows'), (Get-VxProp $os 'displayVersion' '')).Trim()
        build = [int](Get-VxProp $os 'build' 0); formFactor = [string](Get-VxProp $Prof 'formFactor' 'desktop')
        monitorHz = $hz; currentHz = [int](Get-VxProp $disp 'currentHz' $hz); width = [int](Get-VxProp $disp 'width' 0); height = [int](Get-VxProp $disp 'height' 0)
        tier = $tier
    }
}

# ================================================================== storage (sessions, profiles)

function Get-VxTunerDir([string]$Sub = '') {
    $name = 'tuner'
    if ($global:VxCtx.Simulate) { $name = 'tuner-sim' }
    $d = Get-VxDataPath $name
    if ($Sub) { $d = [IO.Path]::Combine($d, $Sub) }
    if (-not [IO.Directory]::Exists($d)) { [void][IO.Directory]::CreateDirectory($d) }
    return $d
}

function Test-VxTunerSessionId([string]$Id) { return ($Id -match '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') }

function Get-VxTunerSession([string]$Id) {
    if (-not (Test-VxTunerSessionId $Id)) { return $null }
    $f = [IO.Path]::Combine((Get-VxTunerDir 'sessions'), $Id + '.json')
    if (-not [IO.File]::Exists($f)) { return $null }
    return (ConvertTo-VxHashtable (Read-VxJsonFile $f))
}

function Save-VxTunerSession($S) {
    $S['updated'] = Get-VxNowIso
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxTunerDir 'sessions'), [string]$S.id + '.json')) -InputObject $S
}

function Get-VxTunerSessionOrThrow($Params) {
    $s = Get-VxTunerSession ([string](Get-VxProp $Params 'sessionId' ''))
    if ($null -eq $s) { throw 'Diese Tuning-Sitzung gibt es nicht (mehr). Starte die Analyse neu.' }
    return $s
}

function Add-VxTunerHistory($S, [string]$Text) {
    $h = New-Object System.Collections.ArrayList
    foreach ($x in @($S.history)) { if ($null -ne $x) { [void]$h.Add($x) } }
    [void]$h.Add([ordered]@{ t = (Get-VxNowIso); text = $Text })
    $S['history'] = $h.ToArray()
}

function Get-VxTunerProfiles {
    $f = [IO.Path]::Combine((Get-VxTunerDir), 'profiles.json')
    if ([IO.File]::Exists($f)) { try { $p = ConvertTo-VxHashtable (Read-VxJsonFile $f); if ($p -is [hashtable] -and $p.games -is [hashtable]) { return $p } } catch { $null = $_ } }
    return @{ games = @{} }
}

function Save-VxTunerProfiles($P) {
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxTunerDir), 'profiles.json')) -InputObject $P
}

# Updates the per-game profile ("Mein FiveM-Profil") after an apply / revert / measurement.
function Update-VxTunerProfile($S, [string]$Event, [string]$Text) {
    $p = Get-VxTunerProfiles
    $k = [string]$S.key
    $g = $p.games[$k]
    if ($null -eq $g) { $g = @{ key = $k; name = ('Mein ' + [string]$S.game.name + '-Profil'); values = @{}; history = @() } }
    $g['gameName'] = [string]$S.game.name
    $g['schemaId'] = [string]$S.schemaId
    $g['gameId'] = [string](Get-VxProp $S.game 'id' '')
    $g['goal'] = [string]$S.goal
    $g['lastSession'] = [string]$S.id
    $g['lastTuned'] = Get-VxNowIso
    $g['active'] = @(Get-VxTunerActiveChanges $S).Count
    $vals = @{}
    foreach ($c in @(Get-VxTunerActiveChanges $S)) { $vals[([string]$c.config + '|' + [string]$c.key)] = [string]$c.to }
    $g['values'] = $vals
    $hist = New-Object System.Collections.ArrayList
    [void]$hist.Add([ordered]@{ sessionId = [string]$S.id; at = (Get-VxNowIso); event = $Event; text = $Text; goal = [string]$S.goal })
    foreach ($x in @($g.history)) { if ($null -ne $x -and $hist.Count -lt 30) { [void]$hist.Add($x) } }
    $g['history'] = $hist.ToArray()
    $p.games[$k] = $g
    Save-VxTunerProfiles $p
}

function Get-VxTunerActiveChanges($S) {
    $out = New-Object System.Collections.ArrayList
    $app = Get-VxProp $S 'applied'
    if ($null -eq $app -or $null -eq $S.plan) { return @() }
    foreach ($c in @($S.plan.changes)) { if ($null -ne $c -and $app.ContainsKey([string]$c.id)) { [void]$out.Add($c) } }
    return $out.ToArray()
}

# /api/tuner/state: profiles, the newest sessions (dashboard tile "Zuletzt getunt"), static data.
function Get-VxTunerStateDto {
    $d = Get-VxTunerData
    $p = Get-VxTunerProfiles
    $profiles = @(@($p.games.Values) | Sort-Object -Property @{ Expression = { [string]$_.lastTuned } } -Descending)
    $recent = New-Object System.Collections.ArrayList
    $dir = Get-VxTunerDir 'sessions'
    foreach ($f in @([IO.Directory]::GetFiles($dir, '*.json') | Sort-Object -Descending | Select-Object -First 12)) {
        try {
            $s = Read-VxJsonFile $f
            [void]$recent.Add([ordered]@{ id = $s.id; key = $s.key; name = $s.game.name; gameId = (Get-VxProp $s.game 'id' ''); goal = $s.goal; status = $s.status; created = $s.created; updated = (Get-VxProp $s 'updated' $s.created)
                    rounds = @(Get-VxProp $s 'rounds' @()).Count; verdict = (Get-VxTunerLastVerdict $s); provider = (Get-VxProp $s 'provider' '') })
        } catch { $null = $_ }
    }
    $games = @($d.order | ForEach-Object { $g = $d.games[$_]; [ordered]@{ id = $g.id; name = $g.name; fullName = $g.fullName; mode = $g.mode; competitive = [bool]$g.competitive } })
    return [ordered]@{
        goals = @($d.common.goals); tiers = @($d.common.tiers); games = $games; privacy = [string]$d.common.privacy; safety = [string]$d.common.safety
        profiles = $profiles; recent = $recent.ToArray(); simulate = [bool]$global:VxCtx.Simulate
        lab = [bool](Get-Command Invoke-VxLabBenchJob -ErrorAction SilentlyContinue)
    }
}

function Get-VxTunerLastVerdict($S) {
    $r = @(Get-VxProp $S 'rounds' @())
    for ($i = $r.Count - 1; $i -ge 0; $i--) {
        $c = Get-VxProp $r[$i] 'compare'
        if ($null -ne $c) { return [ordered]@{ verdict = [string](Get-VxProp $c 'verdict' ''); text = [string](Get-VxProp $c 'text' ''); avgPct = (Get-VxProp (@(Get-VxProp $c 'metrics' @()) | Select-Object -First 1) 'diffPct') } }
    }
    return $null
}

# ================================================================== game list (tuner-scan)

# The schema for a detected game: its own schema (exe / name), else the template of its family, or $null.
function Find-VxTunerSchema($Game) {
    $s = Find-VxTunerStaticSchema $Game
    if ($null -ne $s) { return $s }
    $fam = [string](Get-VxProp $Game 'family' '')
    $id = [string](Get-VxProp $Game 'id' '')
    $fg = [string](Get-VxProp $Game 'familyGame' '')
    if ($fg) { $s = Get-VxTunerGame $fg; if ($null -ne $s) { return $s } }
    if ($fam -and $id -match '^[a-f0-9]{10}$' -and $null -ne (Get-VxTunerData).families[$fam]) { return (Get-VxTunerGame ('f-' + $fam + '-' + $id)) }
    return $null
}

# The schema of data/tuner/games for a detected game (exe name, then name), or $null.
function Find-VxTunerStaticSchema($Game) {
    $d = Get-VxTunerData
    $exe = ([string](Get-VxProp $Game 'exe' (Get-VxPathLeaf ([string](Get-VxProp $Game 'path' ''))))).ToLowerInvariant()
    $name = ([string](Get-VxProp $Game 'name' '')).ToLowerInvariant()
    foreach ($id in $d.order) {
        $g = $d.games[$id]
        foreach ($e in @(Get-VxProp $g.match 'exe' @())) { if ($exe -and $exe -like ([string]$e).ToLowerInvariant()) { return $g } }
    }
    foreach ($id in $d.order) {
        $g = $d.games[$id]
        $no = $false
        foreach ($nn in @(Get-VxProp $g.match 'notNames' @())) { if ($name.Contains(([string]$nn).ToLowerInvariant())) { $no = $true } }
        if ($no) { continue }
        foreach ($n in @(Get-VxProp $g.match 'names' @())) { if ($name -match ('(^|[^a-z0-9])' + [regex]::Escape(([string]$n).ToLowerInvariant()) + '($|[^a-z0-9])')) { return $g } }
    }
    return $null
}

# Config files of a game on this PC: @( @{ id; label; format; path; found; readOnly } ).
function Get-VxTunerConfigState($Fs, $Game) {
    $out = New-Object System.Collections.ArrayList
    foreach ($cfg in @($Game.configs)) {
        if ($null -eq $cfg) { continue }
        $path = $null
        foreach ($pp in @($cfg.paths)) { $hit = @(Resolve-VxTunerConfigFiles $Fs ([string]$pp)); if ($hit.Count -gt 0) { $path = $hit[0]; break } }
        [void]$out.Add(@{ id = [string]$cfg.id; label = [string]$cfg.label; format = [string]$cfg.format; path = $path; found = [bool]$path; cfg = $cfg })
    }
    return $out.ToArray()
}

function Invoke-VxTunerScanJob($Params) {
    Set-VxProgress 0.05 'Suche deine Spiele …'
    $d = Get-VxTunerData
    $fs = Get-VxTunerFs
    $games = @()
    try { if ($global:VxCtx.Windows) { $games = @(Get-VxRealGames) } else { $games = @(Get-VxSimGames) } } catch { Write-VxLog 'warn' ('Spielesuche: ' + $_.Exception.Message) }
    $list = New-Object System.Collections.ArrayList
    $seen = @{}
    $prof = Get-VxTunerProfiles
    $i = 0
    foreach ($g in $games) {
        $i++
        Set-VxProgress (0.1 + 0.6 * $i / [math]::Max(1, $games.Count)) ('Prüfe ' + [string]$g.name + ' …')
        $sch = Find-VxTunerSchema $g
        $key = 'g-' + [string]$g.id
        if ($null -ne $sch) { $key = [string]$sch.id }
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        [void]$list.Add((New-VxTunerGameDto $fs $sch $key $g $prof))
    }
    Set-VxProgress 0.75 'Suche Einstellungsdateien …'
    foreach ($id in $d.order) {
        if ($seen.ContainsKey($id)) { continue }
        $sch = $d.games[$id]
        if ([string]$sch.mode -ne 'files') { continue }
        $cs = @(Get-VxTunerConfigState $fs $sch)
        if (@($cs | Where-Object { $_.found }).Count -eq 0) { continue }
        $seen[$id] = $true
        [void]$list.Add((New-VxTunerGameDto $fs $sch $id $null $prof))
    }
    $sorted = @($list | Sort-Object -Property @{ Expression = { [int]($_.mode -eq 'generic') } }, @{ Expression = { [int](-not $_.configFound) } }, @{ Expression = { [string]$_.name } })
    $n = $sorted.Count
    Write-VxLog 'ok' ('{0} Spiele für den KI-Spiel-Tuner gefunden.' -f $n)
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ games = $sorted; state = (Get-VxTunerStateDto) }
}

function New-VxTunerGameDto($Fs, $Schema, [string]$Key, $Detected, $Profiles) {
    $det = $null
    if ($null -ne $Detected) { $det = [ordered]@{ id = [string]$Detected.id; name = [string]$Detected.name; exe = [string]$Detected.exe; path = [string]$Detected.path; source = [string]$Detected.source } }
    $cfgs = @()
    $mode = 'generic'
    $name = [string](Get-VxProp $Detected 'name' '')
    $competitive = $false
    if ($null -ne $Schema) {
        $mode = [string]$Schema.mode
        $name = [string]$Schema.name
        $competitive = [bool]$Schema.competitive
        $cfgs = @(Get-VxTunerConfigState $Fs $Schema | ForEach-Object { [ordered]@{ id = $_.id; label = $_.label; found = $_.found } })
    }
    $p = $Profiles.games[$Key]
    $pd = $null
    if ($null -ne $p) { $pd = [ordered]@{ name = $p.name; lastTuned = $p.lastTuned; lastSession = $p.lastSession; active = (Get-VxProp $p 'active' 0); goal = $p.goal } }
    return [ordered]@{
        key = $Key; schemaId = $(if ($null -ne $Schema) { [string]$Schema.id } else { $null }); name = $name; mode = $mode; competitive = $competitive
        detected = $det; configs = $cfgs; configFound = (@($cfgs | Where-Object { $_.found }).Count -gt 0); profile = $pd
        antiCheat = $(if ($null -ne $Schema) { [string]$Schema.antiCheat } else { '' })
    }
}

# ================================================================== analyse (tuner-analyze)

function New-VxTunerSessionId { return ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)) }

# The analysed session (hardware, config values, Windows level) as data - not saved. VELOX 4: the boost profile
# (core/GamesBoost.ps1) previews the config changes with it.
function New-VxTunerSessionData($Params) {
    $ctx = $global:VxCtx
    $key = [string](Get-VxProp $Params 'key' '')
    $goal = [string](Get-VxProp $Params 'goal' 'balanced')
    if ((Get-VxTunerGoalIds) -notcontains $goal) { $goal = 'balanced' }
    $gp = Get-VxProp $Params 'game'
    $schema = $null
    if ($key -notmatch '^g-') { $schema = Get-VxTunerGame $key; if ($null -eq $schema) { throw 'Dieses Spiel kennt der KI-Spiel-Tuner nicht.' } }
    elseif ($key -notmatch '^g-[a-f0-9]{10}$') { throw 'Ungültiges Spiel.' }
    if ($goal -eq 'esport' -and ($null -eq $schema -or -not [bool]$schema.competitive)) { $goal = 'fps' }
    Set-VxProgress 0.05 'Lese deine Hardware …'
    $prof = Confirm-VxProfile
    $hw = Get-VxTunerHardware $prof
    $target = [int](Get-VxProp $Params 'targetFps' 0)
    if ($target -lt 30 -or $target -gt 1000) { $target = [int]$hw.monitorHz }
    $exePath = [string](Get-VxProp $gp 'path' '')
    if ($exePath -and -not (Test-VxExePath $exePath)) { $exePath = '' }
    $gameName = [string](Get-VxProp $gp 'name' '')
    if ($null -ne $schema) { $gameName = [string]$schema.name }
    if (-not $gameName) { $gameName = 'Unbekanntes Spiel' }
    if ($gameName.Length -gt 80) { $gameName = $gameName.Substring(0, 80) }
    $game = [ordered]@{ name = $gameName; fullName = $(if ($null -ne $schema) { [string]$schema.fullName } else { $gameName }); id = [string](Get-VxProp $gp 'id' ''); exe = (Get-VxPathLeaf $exePath); path = $exePath; source = [string](Get-VxProp $gp 'source' '') }
    if ($game.id -notmatch '^[a-f0-9]{10}$') { $game.id = '' }
    Write-VxLog 'info' ('Analysiere {0} auf {1} mit {2}.' -f $gameName, $hw.cpu, $hw.gpu)
    Set-VxProgress 0.3 ('Lese die Einstellungen von ' + $gameName + ' …')
    $fs = Get-VxTunerFs
    $configs = New-Object System.Collections.ArrayList
    if ($null -ne $schema) {
        foreach ($c in @(Get-VxTunerConfigState $fs $schema)) {
            $vals = [ordered]@{}
            $note = ''
            $ro = $false; $sha = ''
            if ($c.found) {
                try {
                    $f = Read-VxTunerFile $fs $c.path
                    $dec = ConvertFrom-VxTunerBytes $f.bytes
                    $ro = [bool]$f.readOnly; $sha = $f.sha
                    if (-not $dec.ok) { $note = 'Die Datei hat eine ungewöhnliche Kodierung – VELOX ändert sie nicht.' }
                    else {
                        $keys = [string[]]@($c.cfg.keys | ForEach-Object { [string]$_.key })
                        $raw = Read-VxTunerTextValues $dec.text $c.format $keys
                        foreach ($k in @($c.cfg.keys)) {
                            if (-not $raw.ContainsKey([string]$k.key)) { continue }
                            $v = $raw[[string]$k.key]
                            $vals[[string]$k.key] = [ordered]@{ value = $v; label = (Get-VxTunerValueLabel $k $v); valid = (Test-VxTunerValue $k $v).ok; keyLabel = [string]$k.label }
                        }
                        Write-VxLog 'info' ('Prüfe: {0} – {1} von {2} Einstellungen gelesen.' -f $c.label, @($vals.Keys).Count, @($c.cfg.keys).Count)
                    }
                } catch { $note = 'Datei nicht lesbar: ' + $_.Exception.Message }
            } else { Write-VxLog 'warn' ('{0} nicht gefunden – starte das Spiel einmal und ändere eine Grafikeinstellung, dann legt es die Datei an.' -f $c.label) }
            $roCfg = Get-VxProp $c.cfg 'readOnly'
            [void]$configs.Add([ordered]@{ id = $c.id; label = $c.label; format = $c.format; found = $c.found; path = $c.path; readOnly = $ro; sha = $sha; note = $note; values = $vals
                    readOnlyAllowed = [bool](Get-VxProp $roCfg 'allowed' $false); readOnlyWhy = [string](Get-VxProp $roCfg 'why' '') })
        }
    }
    Set-VxProgress 0.6 'Prüfe Windows-Einstellungen für das Spiel …'
    $boost = $null
    if ($exePath) { try { $boost = Get-VxGameBoostState $exePath } catch { $boost = $null } }
    $tweaks = New-Object System.Collections.ArrayList
    $tids = @('gaming.gamedvr-off', 'gaming.gamemode-on')
    if ($null -ne $schema) { $tids = @($schema.tweaks) }
    foreach ($tid in $tids) {
        $t = Get-VxTweak ([string]$tid)
        if ($null -eq $t) { continue }
        [void]$tweaks.Add([ordered]@{ id = [string]$t.id; name = [string]$t.name; risk = [string]$t.risk; status = [string]$ctx.State.statuses[[string]$t.id] })
    }
    $running = @()
    if ($null -ne $schema) { $running = @(Get-VxTunerRunning $schema) }
    $s = [ordered]@{
        id = (New-VxTunerSessionId); created = (Get-VxNowIso); key = $key; schemaId = $(if ($null -ne $schema) { [string]$schema.id } else { $null })
        mode = $(if ($null -ne $schema) { [string]$schema.mode } else { 'generic' }); game = $game; goal = $goal; targetFps = $target; hardware = $hw
        analysis = [ordered]@{ configs = $configs.ToArray(); windows = [ordered]@{ exePath = $exePath; gpu = [bool](Get-VxProp $boost 'gpu' $false); fso = [bool](Get-VxProp $boost 'fso' $false) }; tweaks = $tweaks.ToArray(); running = $running; fsMode = $fs.mode }
        plan = $null; applied = @{}; rounds = @(); status = 'analyzed'; provider = ''; history = @(); pendingBefore = $null
    }
    return $s
}

function Invoke-VxTunerAnalyzeJob($Params) {
    $s = New-VxTunerSessionData $Params
    $schema = $null
    if ($s.schemaId) { $schema = Get-VxTunerGame ([string]$s.schemaId) }
    $configs = @($s.analysis.configs)
    $gameName = [string]$s.game.name
    $goal = [string]$s.goal
    Add-VxTunerHistory $s ('Analyse: {0}, Ziel {1}' -f $gameName, (Get-VxTunerGoalLabel $goal))
    Save-VxTunerSession $s
    $found = @($configs | Where-Object { $_.found }).Count
    if ($null -eq $schema) { Write-VxLog 'ok' 'Unbekanntes Spiel: VELOX stellt Windows-Ebene und eine KI-Checkliste zusammen.' }
    elseif ([string]$schema.mode -eq 'guide') { Write-VxLog 'ok' ([string]$schema.name + ': nur Checkliste und Windows-Ebene – ' + [string]$schema.note) }
    else { Write-VxLog 'ok' ('Analyse fertig: {0} von {1} Einstellungsdateien gefunden.' -f $found, $configs.Count) }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ session = (Get-VxTunerSessionDto $s) }
}

function Get-VxTunerGoalLabel([string]$Goal) {
    foreach ($g in @((Get-VxTunerData).common.goals)) { if ([string]$g.id -eq $Goal) { return [string]$g.label } }
    return $Goal
}

# The session as the UI gets it (adds the static texts of its game).
function Get-VxTunerSessionDto($S) {
    $d = Get-VxTunerData
    $sch = $null
    if ($S.schemaId) { $sch = Get-VxTunerGame ([string]$S.schemaId) }
    $info = [ordered]@{ note = ''; antiCheat = ''; competitive = $false; mode = [string]$S.mode; sources = @(); launchOptions = @() }
    if ($null -ne $sch) {
        $info.note = [string]$sch.note; $info.antiCheat = [string]$sch.antiCheat; $info.competitive = [bool]$sch.competitive
        $info.sources = @((Get-VxTunerSources $sch).Values | Where-Object { $_.id -notmatch '^ms-' })
    }
    $out = [ordered]@{}
    foreach ($k in @($S.Keys)) { $out[$k] = $S[$k] }
    $out['info'] = $info
    $out['goalLabel'] = Get-VxTunerGoalLabel ([string]$S.goal)
    $out['safety'] = [string]$d.common.safety
    $out['privacy'] = [string]$d.common.privacy
    $out['simulate'] = [bool]$global:VxCtx.Simulate
    return $out
}

# ================================================================== apply (tuner-apply)

function Get-VxTunerBackupDir([string]$SessionId) { return (Get-VxTunerDir ('backups\' + $SessionId).Replace('\', [string][IO.Path]::DirectorySeparatorChar)) }

function Assert-VxTunerClosed($Schema) {
    if ($null -eq $Schema) { return }
    $run = @(Get-VxTunerRunning $Schema)
    if ($run.Count -gt 0) { throw ('Schließ das Spiel zuerst: {0} läuft noch ({1}). Danach auf „Erneut versuchen“ klicken.' -f [string]$Schema.name, ($run -join ', ')) }
}

function Invoke-VxTunerApplyJob($Params) {
    $ctx = $global:VxCtx
    $s = Get-VxTunerSessionOrThrow $Params
    if ($null -eq $s.plan) { throw 'Es gibt noch keinen Plan – erst die KI-Recherche starten.' }
    $ids = @(@(Get-VxProp $Params 'changeIds' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    $roWanted = @(@(Get-VxProp $Params 'readOnly' @()) | ForEach-Object { [string]$_ })
    $sel = @(@($s.plan.changes) | Where-Object { $null -ne $_ -and $ids -contains [string]$_.id -and -not $s.applied.ContainsKey([string]$_.id) })
    if ($sel.Count -eq 0 -and $roWanted.Count -eq 0) { throw 'Keine Änderung ausgewählt.' }
    $schema = $null
    if ($s.schemaId) { $schema = Get-VxTunerGame ([string]$s.schemaId) }
    Set-VxProgress 0.05 'Prüfe, ob das Spiel geschlossen ist …'
    if (@($sel | Where-Object { $_.kind -eq 'file' }).Count -gt 0 -or $roWanted.Count -gt 0) { Assert-VxTunerClosed $schema }
    $fs = Get-VxTunerFs
    $label = 'KI-Spiel-Tuner: ' + [string]$s.game.name
    $J = New-VxJournal 'tuner' $label
    Invoke-VxAutoRestorePoint $label $J
    $done = New-Object System.Collections.ArrayList
    $failed = New-Object System.Collections.ArrayList
    $bdir = Get-VxTunerBackupDir ([string]$s.id)
    try {
        # ---- game config files: one write per file, journalled with a byte-exact backup first
        $byCfg = @{}
        foreach ($c in @($sel | Where-Object { $_.kind -eq 'file' })) { if (-not $byCfg.ContainsKey([string]$c.config)) { $byCfg[[string]$c.config] = New-Object System.Collections.ArrayList }; [void]$byCfg[[string]$c.config].Add($c) }
        foreach ($cid in $roWanted) { if (-not $byCfg.ContainsKey($cid)) { $byCfg[$cid] = New-Object System.Collections.ArrayList } }
        $n = 0
        foreach ($cid in @($byCfg.Keys)) {
            Test-VxCancel
            $n++
            $acfg = @($s.analysis.configs | Where-Object { [string]$_.id -eq $cid })[0]
            if ($null -eq $acfg -or -not $acfg.found) { foreach ($c in $byCfg[$cid]) { [void]$failed.Add([ordered]@{ id = $c.id; error = 'Einstellungsdatei nicht gefunden.' }) }; continue }
            Set-VxProgress (0.1 + 0.6 * $n / [math]::Max(1, $byCfg.Count)) ('Schreibe ' + [string]$acfg.label + ' …')
            try {
                $r = Set-VxTunerConfigValues $fs $s $schema $acfg $byCfg[$cid] ($roWanted -contains $cid) $J $bdir 'apply'
                foreach ($c in $byCfg[$cid]) {
                    if ($r.applied -contains [string]$c.key) { [void]$done.Add($c); $s.applied[[string]$c.id] = [ordered]@{ at = (Get-VxNowIso); journalId = $J.id } }
                    else { [void]$failed.Add([ordered]@{ id = $c.id; error = 'Die Einstellung steht nicht (mehr) in der Datei.' }) }
                }
                if ($roWanted -contains $cid) { $s['readOnly'] = @(@(Get-VxProp $s 'readOnly' @()) + $cid | Select-Object -Unique) }
            } catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $m = Get-VxErrorText $_
                Write-VxLog 'error' ([string]$acfg.label + ': ' + $m)
                foreach ($c in $byCfg[$cid]) { [void]$failed.Add([ordered]@{ id = $c.id; error = $m }) }
            }
        }
        # ---- Windows level: per-app GPU preference, fullscreen optimisation flag, catalog tweaks
        foreach ($c in @($sel | Where-Object { $_.kind -ne 'file' })) {
            Test-VxCancel
            try {
                $r = Set-VxTunerWindowsItem $s $c $true $J
                if ($r) { [void]$done.Add($c); $s.applied[[string]$c.id] = [ordered]@{ at = (Get-VxNowIso); journalId = $J.id; before = $r.before } }
            } catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $m = Get-VxErrorText $_
                Write-VxLog 'error' ([string]$c.label + ': ' + $m)
                [void]$failed.Add([ordered]@{ id = $c.id; error = $m })
            }
        }
    } finally {
        $backupId = Complete-VxJournal $J
        Save-VxState
        Save-VxSim
    }
    # rounds: the first apply opens round 1 (its VORHER run is the one measured before applying)
    $rounds = New-Object System.Collections.ArrayList
    foreach ($r in @($s.rounds)) { if ($null -ne $r) { [void]$rounds.Add($r) } }
    $cur = $null
    if ($rounds.Count -gt 0) { $cur = $rounds[$rounds.Count - 1] }
    if ($null -eq $cur -or $null -ne (Get-VxProp $cur 'after')) {
        $before = $s.pendingBefore
        $beforeRun = Get-VxProp $s 'pendingBeforeRun'
        if ($null -ne $cur -and $null -ne (Get-VxProp $cur 'after')) { $before = $cur.after; $beforeRun = Get-VxProp $cur 'afterRun' }
        $cur = [ordered]@{ n = $rounds.Count + 1; changeIds = @(); reverted = @(); journalIds = @(); before = $before; beforeRun = $beforeRun; after = $null; afterRun = $null; compare = $null; decision = $null; valuesCheck = $null }
        [void]$rounds.Add($cur)
    }
    $cur['changeIds'] = @(@($cur.changeIds) + @($done | ForEach-Object { [string]$_.id }) | Select-Object -Unique)
    if ($backupId) { $cur['journalIds'] = @(@($cur.journalIds) + $backupId) }
    $s['rounds'] = $rounds.ToArray()
    $s['status'] = 'applied'
    $txt = ('{0} Änderungen angewendet' -f $done.Count)
    if ($failed.Count -gt 0) { $txt += (', {0} fehlgeschlagen' -f $failed.Count) }
    Add-VxTunerHistory $s ('Runde {0}: {1}' -f $cur.n, $txt)
    Save-VxTunerSession $s
    Update-VxTunerProfile $s 'apply' $txt
    if ($done.Count -gt 0) { Write-VxLog 'ok' ($txt + '. Starte das Spiel neu, damit alles wirkt.') }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ session = (Get-VxTunerSessionDto $s); applied = @($done | ForEach-Object { [string]$_.id }); failed = $failed.ToArray(); backupId = $backupId }
}

# Writes changes (list of plan changes, or @{ key; to } pairs) into one config file. Mode 'apply'
# sets .to, 'revert' sets .from. Journal entry + backup BEFORE the write. Returns @{ applied }.
function Set-VxTunerConfigValues($Fs, $S, $Schema, $ACfg, $Changes, [bool]$SetReadOnly, $J, [string]$BackupDir, [string]$Mode) {
    $path = [string]$ACfg.path
    $f = Read-VxTunerFile $Fs $path
    if ($null -eq $f) { throw 'Die Einstellungsdatei ist nicht mehr da.' }
    $dec = ConvertFrom-VxTunerBytes $f.bytes
    if (-not $dec.ok) { throw 'Die Datei hat eine ungewöhnliche Kodierung – VELOX ändert sie nicht.' }
    $cfgDef = @($Schema.configs | Where-Object { [string]$_.id -eq [string]$ACfg.id })[0]
    $map = @{}
    $pairs = New-Object System.Collections.ArrayList
    foreach ($c in @($Changes)) {
        $kd = Get-VxTunerKeyDef $Schema ([string]$ACfg.id) ([string]$c.key)
        if ($null -eq $kd) { continue }
        $want = [string]$c.to
        if ($Mode -eq 'revert') { $want = [string]$c.from }
        $tv = Test-VxTunerValue $kd $want
        if (-not $tv.ok -and $Mode -eq 'apply') { continue }
        $val = $want
        if ($tv.ok) { $val = $tv.value }
        $map[[string]$c.key] = $val
    }
    $old = Read-VxTunerTextValues $dec.text ([string]$ACfg.format) ([string[]]@($map.Keys))
    $set = Set-VxTunerTextValues $dec.text ([string]$ACfg.format) $map
    foreach ($k in $set.applied) { [void]$pairs.Add([ordered]@{ key = $k; from = $old[$k]; to = $map[$k] }) }
    $newBytes = ConvertTo-VxTunerBytes $set.text $dec.encoding
    # first time this session touches the file: keep the original bytes for the exact "Alles zurück"
    $orig = [IO.Path]::Combine($BackupDir, ('orig-' + [string]$ACfg.id + '.bin'))
    if (-not [IO.File]::Exists($orig)) {
        [IO.File]::WriteAllBytes($orig, $f.bytes)
        Write-VxJsonFile -Path ($orig + '.json') -InputObject ([ordered]@{ path = $path; sha256 = $f.sha; readOnly = [bool]$f.readOnly; saved = (Get-VxNowIso) })
    }
    $bname = [string]$J.id + '-' + [string]$ACfg.id + '.bin'
    [IO.File]::WriteAllBytes([IO.Path]::Combine($BackupDir, $bname), $f.bytes)
    $ro = $null
    if ($SetReadOnly) { $ro = $true }
    $afterRo = [bool]$f.readOnly
    if ($null -ne $ro) { $afterRo = [bool]$ro }
    $summary = @($pairs | ForEach-Object { (Get-VxTunerShortKey $_.key) + '=' + $_.to }) -join ', '
    $beforeSum = @($pairs | ForEach-Object { (Get-VxTunerShortKey $_.key) + '=' + $_.from }) -join ', '
    Add-VxJournalEntry $J ([ordered]@{
            op = 'gamecfg'; path = $path; game = [string]$S.schemaId; config = [string]$ACfg.id; label = ([string]$S.game.name + ' – ' + [string]$ACfg.label)
            session = [string]$S.id; backup = ([string]$S.id + '/' + $bname); sha256Before = $f.sha; sha256After = (Get-VxTunerSha256 $newBytes)
            readOnlyBefore = [bool]$f.readOnly; readOnlyAfter = $afterRo; keys = $pairs.ToArray(); before = $beforeSum; after = $summary; tweakId = 'tuner'
        })
    Save-VxTunerFile $Fs $path $newBytes $ro
    # read back: every value must now be what VELOX wrote
    $chk = Read-VxTunerTextValues ((ConvertFrom-VxTunerBytes ([IO.File]::ReadAllBytes((Get-VxTunerDiskPath $Fs $path)))).text) ([string]$ACfg.format) ([string[]]@($map.Keys))
    foreach ($k in $set.applied) { if ([string]$chk[$k] -ne [string]$map[$k]) { throw ('Nach dem Schreiben steht für {0} ein anderer Wert in der Datei.' -f $k) } }
    $verb = 'geändert'
    if ($Mode -eq 'revert') { $verb = 'zurückgesetzt' }
    Write-VxLog 'ok' ('{0}: {1} Werte {2}{3}.' -f [string]$ACfg.label, $set.applied.Count, $verb, $(if ($SetReadOnly) { ', schreibgeschützt' } else { '' }))
    $null = $cfgDef
    return @{ applied = $set.applied; pairs = $pairs.ToArray() }
}

function Get-VxTunerShortKey([string]$Key) {
    $k = $Key
    $i = $k.LastIndexOfAny([char[]]@('|', '/'))
    if ($i -ge 0) { $k = $k.Substring($i + 1) }
    return $k
}

# Windows-level item of a plan: gpu / fso (per exe, the same values the game booster sets) or a
# catalog tweak. Returns @{ before } when something was changed / was already so, throws on errors.
function Set-VxTunerWindowsItem($S, $C, [bool]$On, $J) {
    $ctx = $global:VxCtx
    $exe = [string]$S.analysis.windows.exePath
    switch ([string]$C.kind) {
        'gpu' {
            if (-not $exe) { throw 'Der Pfad zur .exe des Spiels ist unbekannt – füge das Spiel auf der Seite „Spiele“ hinzu.' }
            $gk = 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences'
            $cur = Get-VxRegValue $gk $exe
            $curText = ''
            if ($cur.exists) { $curText = [string]$cur.value }
            $new = Set-VxGpuPrefString $curText $On
            if ($null -eq $new) { $null = Set-VxRegJ $J $gk $exe $null $null 'game' } else { $null = Set-VxRegJ $J $gk $exe 'String' $new 'game' }
            Write-VxLog 'ok' ('Grafikkarte: Höchstleistung für {0} {1}.' -f (Get-VxPathLeaf $exe), $(if ($On) { 'an' } else { 'aus' }))
            return @{ before = $curText }
        }
        'fso' {
            if (-not $exe) { throw 'Der Pfad zur .exe des Spiels ist unbekannt – füge das Spiel auf der Seite „Spiele“ hinzu.' }
            $lk = 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
            $cur = Get-VxRegValue $lk $exe
            $curText = ''
            if ($cur.exists) { $curText = [string]$cur.value }
            $new = Set-VxLayerFlag $curText 'DISABLEDXMAXIMIZEDWINDOWEDMODE' $On
            if ($null -eq $new) { $null = Set-VxRegJ $J $lk $exe $null $null 'game' } else { $null = Set-VxRegJ $J $lk $exe 'String' $new 'game' }
            Write-VxLog 'ok' ('Vollbild-Optimierung für {0} {1}.' -f (Get-VxPathLeaf $exe), $(if ($On) { 'aus' } else { 'wieder an' }))
            return @{ before = $curText }
        }
        'tweak' {
            $t = Get-VxTweak ([string]$C.key)
            if ($null -eq $t) { throw 'Unbekannter Tweak.' }
            $mode = 'revert'
            if ($On) { $mode = 'apply' }
            $r = Invoke-VxTweakChange $t $mode $J
            if ($null -ne $r.status) { $ctx.State.statuses[[string]$t.id] = $r.status }
            if (-not $r.ok) { throw ([string]$r.error) }
            if ($r.changed -gt 0) { foreach ($k in @('explorer', 'reboot', 'logoff')) { if ([string]$t.needs -eq $k) { Add-VxNeeds $k } } }
            Write-VxLog 'ok' ('{0}: {1}' -f [string]$t.name, $(if ($On) { 'angewendet' } else { 'zurückgesetzt' }))
            return @{ before = $null }
        }
    }
    throw 'Unbekannte Änderung.'
}

# ================================================================== revert (tuner-revert)

# params: sessionId, all (bool) | changeIds, nextRound (bool: round 2/3 starts with these reverted)
function Invoke-VxTunerRevertJob($Params) {
    $s = Get-VxTunerSessionOrThrow $Params
    $all = [bool](Get-VxProp $Params 'all' $false)
    $next = [bool](Get-VxProp $Params 'nextRound' $false)
    $ids = @(@(Get-VxProp $Params 'changeIds' @()) | ForEach-Object { [string]$_ })
    $active = @(Get-VxTunerActiveChanges $s)
    $sel = @($active | Where-Object { $all -or $ids -contains [string]$_.id })
    $schema = $null
    if ($s.schemaId) { $schema = Get-VxTunerGame ([string]$s.schemaId) }
    $fs = Get-VxTunerFs
    $bdir = Get-VxTunerBackupDir ([string]$s.id)
    $hasFiles = (@($sel | Where-Object { $_.kind -eq 'file' }).Count -gt 0) -or ($all -and @([IO.Directory]::GetFiles($bdir, 'orig-*.bin')).Count -gt 0)
    if ($sel.Count -eq 0 -and -not $hasFiles) { throw 'Nichts zum Zurücknehmen – diese Änderungen sind nicht (mehr) aktiv.' }
    if ($hasFiles) { Assert-VxTunerClosed $schema }
    $label = 'KI-Spiel-Tuner: ' + [string]$s.game.name + ' zurück'
    $J = New-VxJournal 'tuner' $label
    $done = New-Object System.Collections.ArrayList
    $failed = New-Object System.Collections.ArrayList
    try {
        if ($all) {
            # every file back to its exact original bytes (and its read-only state)
            foreach ($o in @([IO.Directory]::GetFiles($bdir, 'orig-*.bin'))) {
                Test-VxCancel
                $meta = Read-VxJsonFile ($o + '.json')
                $cid = [IO.Path]::GetFileNameWithoutExtension($o).Substring(5)
                Set-VxProgress 0.3 ('Stelle die Originaldatei wieder her: ' + (Get-VxPathLeaf ([string]$meta.path)))
                try {
                    Restore-VxTunerBytes $fs $s $cid ([string]$meta.path) ([IO.File]::ReadAllBytes($o)) ([string]$meta.sha256) ([bool]$meta.readOnly) $J $bdir
                    foreach ($c in @($sel | Where-Object { $_.kind -eq 'file' -and [string]$_.config -eq $cid })) { [void]$done.Add($c) }
                } catch {
                    if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                    $m = Get-VxErrorText $_
                    Write-VxLog 'error' $m
                    foreach ($c in @($sel | Where-Object { $_.kind -eq 'file' -and [string]$_.config -eq $cid })) { [void]$failed.Add([ordered]@{ id = $c.id; error = $m }) }
                }
            }
            $s['readOnly'] = @()
        } else {
            $byCfg = @{}
            foreach ($c in @($sel | Where-Object { $_.kind -eq 'file' })) { if (-not $byCfg.ContainsKey([string]$c.config)) { $byCfg[[string]$c.config] = New-Object System.Collections.ArrayList }; [void]$byCfg[[string]$c.config].Add($c) }
            foreach ($cid in @($byCfg.Keys)) {
                $acfg = @($s.analysis.configs | Where-Object { [string]$_.id -eq $cid })[0]
                try {
                    $r = Set-VxTunerConfigValues $fs $s $schema $acfg $byCfg[$cid] $false $J $bdir 'revert'
                    foreach ($c in $byCfg[$cid]) { if ($r.applied -contains [string]$c.key) { [void]$done.Add($c) } }
                } catch {
                    if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                    $m = Get-VxErrorText $_
                    foreach ($c in $byCfg[$cid]) { [void]$failed.Add([ordered]@{ id = $c.id; error = $m }) }
                }
            }
        }
        foreach ($c in @($sel | Where-Object { $_.kind -ne 'file' })) {
            try { $null = Set-VxTunerWindowsItem $s $c $false $J; [void]$done.Add($c) } catch { [void]$failed.Add([ordered]@{ id = $c.id; error = (Get-VxErrorText $_) }) }
        }
    } finally {
        $backupId = Complete-VxJournal $J
        Save-VxState
        Save-VxSim
    }
    foreach ($c in $done) { $s.applied.Remove([string]$c.id) }
    $rounds = New-Object System.Collections.ArrayList
    foreach ($r in @($s.rounds)) { if ($null -ne $r) { [void]$rounds.Add($r) } }
    if ($next -and $rounds.Count -gt 0) {
        if ($rounds.Count -ge 3) { throw 'Es gibt höchstens drei Runden.' }
        $prev = $rounds[$rounds.Count - 1]
        [void]$rounds.Add([ordered]@{ n = $rounds.Count + 1; changeIds = @(); reverted = @($done | ForEach-Object { [string]$_.id }); journalIds = @($backupId | Where-Object { $_ }); before = (Get-VxProp $prev 'after'); beforeRun = (Get-VxProp $prev 'afterRun'); after = $null; afterRun = $null; compare = $null; decision = $null; valuesCheck = $null })
        $s['rounds'] = $rounds.ToArray()
    }
    if ($all -or @(Get-VxTunerActiveChanges $s).Count -eq 0) { $s['status'] = 'reverted' } else { $s['status'] = 'applied' }
    $txt = ('{0} Änderungen zurückgenommen' -f $done.Count)
    if ($all) { $txt = 'Alles zurück auf den Stand vor dem Tuning' }
    Add-VxTunerHistory $s $txt
    Save-VxTunerSession $s
    Update-VxTunerProfile $s 'revert' $txt
    Write-VxLog 'ok' ($txt + '.')
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ session = (Get-VxTunerSessionDto $s); reverted = @($done | ForEach-Object { [string]$_.id }); failed = $failed.ToArray(); backupId = $backupId }
}

# Writes exact bytes back (journalled, the current content backed up first) and checks the hash.
function Restore-VxTunerBytes($Fs, $S, [string]$ConfigId, [string]$Path, [byte[]]$Bytes, [string]$Sha, [bool]$ReadOnly, $J, [string]$BackupDir) {
    if ((Get-VxTunerSha256 $Bytes) -ne $Sha) { throw 'Die Sicherung der Einstellungsdatei ist beschädigt – sie wird nicht zurückgeschrieben.' }
    $cur = Read-VxTunerFile $Fs $Path
    $curBytes = [byte[]]@()
    $curSha = ''
    $curRo = $false
    if ($null -ne $cur) { $curBytes = $cur.bytes; $curSha = $cur.sha; $curRo = [bool]$cur.readOnly }
    $bname = [string]$J.id + '-' + $ConfigId + '.bin'
    [IO.File]::WriteAllBytes([IO.Path]::Combine($BackupDir, $bname), $curBytes)
    $sid = ''
    $gid = ''
    $glabel = ''
    if ($null -ne $S) { $sid = [string]$S.id; $gid = [string]$S.schemaId; $glabel = [string]$S.game.name + ' – ' }
    Add-VxJournalEntry $J ([ordered]@{
            op = 'gamecfg'; path = $Path; game = $gid; config = $ConfigId; label = ($glabel + (Get-VxPathLeaf $Path) + ' (Original)')
            session = $sid; backup = ([IO.Path]::GetFileName($BackupDir) + '/' + $bname); sha256Before = $curSha; sha256After = $Sha
            readOnlyBefore = $curRo; readOnlyAfter = $ReadOnly; keys = @(); before = 'geänderte Datei'; after = 'Original'; tweakId = 'tuner'
        })
    Save-VxTunerFile $Fs $Path $Bytes $ReadOnly
    Write-VxLog 'ok' ('{0}: wieder genau wie vorher (Prüfsumme stimmt).' -f (Get-VxPathLeaf $Path))
}

# ================================================================== journal hook (Sicherungen page)
# core/Engine.ps1 Restore-VxEntry / Test-VxEntryAllowed / Get-VxEntryLabel call these for op gamecfg.

# Every config path the tuner schemas resolve to on this PC (lower case).
function Get-VxTunerKnownConfigPaths {
    $fs = Get-VxTunerFs
    $set = @{}
    $d = Get-VxTunerData
    foreach ($id in $d.order) {
        foreach ($cfg in @($d.games[$id].configs)) {
            foreach ($pp in @($cfg.paths)) { foreach ($p in @(Resolve-VxTunerConfigFiles $fs ([string]$pp))) { $set[$p.ToLowerInvariant()] = $true } }
        }
    }
    # VELOX 4: settings files of games of a known family (unknown games of an engine) and Steam's launch options file
    try {
        $known = Get-VxGameKnown
        foreach ($gid in @($known.Keys)) {
            $kk = $known[$gid]
            if ($null -eq $kk -or $null -eq $d.families[[string]$kk.family]) { continue }
            $sch = New-VxTunerFamilySchema ([string]$kk.family) ([string]$gid)
            if ($null -eq $sch) { continue }
            foreach ($cfg in @($sch.configs)) { foreach ($pp in @($cfg.paths)) { foreach ($p in @(Resolve-VxTunerConfigFiles $fs ([string]$pp))) { $set[$p.ToLowerInvariant()] = $true } } }
        }
        foreach ($p in @(Resolve-VxTunerConfigFiles $fs '%STEAM%\userdata\*\config\localconfig.vdf')) { $set[$p.ToLowerInvariant()] = $true }
    } catch { $null = $_ }
    return $set
}

# $null when the journal entry may be replayed, else a German reason.
function Test-VxTunerFileEntryAllowed($E) {
    $no = 'passt zu keiner Spiel-Einstellungsdatei des KI-Spiel-Tuners und wird aus Sicherheitsgründen nicht wiederhergestellt.'
    $path = [string](Get-VxProp $E 'path' '')
    $b = [string](Get-VxProp $E 'backup' '')
    if (-not $path -or $b -notmatch '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}/[0-9]{8}-[0-9]{6}-[a-z]+(-[0-9]+)?-[a-z0-9]+\.bin$') { return $no }
    if (-not (Get-VxTunerKnownConfigPaths).ContainsKey($path.ToLowerInvariant())) { return $no }
    return $null
}

# Restore of one gamecfg entry: the file goes back to the bytes it had before that change.
function Restore-VxTunerFileEntry($J, $E) {
    $fs = Get-VxTunerFs
    $b = ([string]$E.backup).Split('/')
    $bdir = Get-VxTunerBackupDir $b[0]
    $file = [IO.Path]::Combine($bdir, $b[1])
    if (-not [IO.File]::Exists($file)) { throw 'Die Sicherung der Einstellungsdatei fehlt.' }
    $sch = Get-VxTunerGame ([string](Get-VxProp $E 'game' ''))
    Assert-VxTunerClosed $sch
    if ([string](Get-VxProp $E 'config' '') -eq 'steamlaunch') { Assert-VxSteamClosed }
    Restore-VxTunerBytes $fs $null ([string]$E.config) ([string]$E.path) ([IO.File]::ReadAllBytes($file)) ([string]$E.sha256Before) ([bool](Get-VxProp $E 'readOnlyBefore' $false)) $J $bdir
}

function Get-VxTunerEntryLabel($E) { return ('Spiel-Einstellungen: ' + [string](Get-VxProp $E 'label' (Get-VxPathLeaf ([string]$E.path)))) }

# ================================================================== measuring (tuner-bench)

# The process the Gaming Lab measures for a game.
function Get-VxTunerBenchExe($S) {
    switch ([string]$S.schemaId) {
        'fivem' { return 'FiveM_GTAProcess.exe' }
        'minecraft' { return 'javaw.exe' }
        'gta5' { return 'GTA5.exe' }
    }
    $e = [string]$S.game.exe
    if (-not $e -and $S.schemaId) { $e = [string]@((Get-VxTunerGame ([string]$S.schemaId)).processes)[0] }
    return $e
}

# params: sessionId, phase before|after, seconds (5..120, 30), delay (0..30, 10)
function Invoke-VxTunerBenchJob($Params) {
    $ctx = $global:VxCtx
    $s = Get-VxTunerSessionOrThrow $Params
    $phase = [string](Get-VxProp $Params 'phase' 'before')
    if (@('before', 'after') -notcontains $phase) { $phase = 'before' }
    $sec = [int](Get-VxProp $Params 'seconds' 30); if ($sec -lt 5) { $sec = 5 }; if ($sec -gt 120) { $sec = 120 }
    $delay = [int](Get-VxProp $Params 'delay' 10); if ($delay -lt 0) { $delay = 0 }; if ($delay -gt 30) { $delay = 30 }
    $rounds = New-Object System.Collections.ArrayList
    foreach ($r in @($s.rounds)) { if ($null -ne $r) { [void]$rounds.Add($r) } }
    $cur = $null
    if ($rounds.Count -gt 0) { $cur = $rounds[$rounds.Count - 1] }
    if ($phase -eq 'after' -and $null -eq $cur) { throw 'Erst Änderungen anwenden, dann NACHHER messen.' }
    $n = 1
    if ($null -ne $cur) { $n = [int]$cur.n }
    if ($phase -eq 'before' -and $null -ne $cur -and $null -ne (Get-VxProp $cur 'after')) { $n++ }
    $exe = Get-VxTunerBenchExe $s
    $tag = ('tuner:{0}:{1}:r{2}:{3}' -f [string]$s.key, [string]$s.id, $n, $phase)
    if ($tag.Length -gt 80) { $tag = $tag.Substring(0, 80) }
    $label = ('{0} R{1} {2}' -f [string]$s.game.name, $n, $(if ($phase -eq 'before') { 'Vorher' } else { 'Nachher' }))
    if ($label.Length -gt 40) { $label = $label.Substring(0, 40) }
    $bp = [ordered]@{ exe = $exe; name = [string]$s.game.name; gameId = [string]$s.game.id; seconds = $sec; delay = $delay; label = $label; tag = $tag; source = 'tuner' }
    $run = $null
    $hasLab = [bool](Get-Command Invoke-VxLabBenchJob -ErrorAction SilentlyContinue)
    # Testmodus: the Gaming Lab makes up frames - give it a plausible FPS level for this state so
    # the VORHER/NACHHER screens show something (a test that set TestLabFps keeps its own value)
    $restoreFps = $false; $oldFps = $null; $oldSeed = $null
    if ($ctx.Simulate -and -not ($ctx.ContainsKey('TestLabFps') -and $null -ne $ctx.TestLabFps -and -not $ctx.ContainsKey('TunerSimFps'))) {
        $restoreFps = $true
        $oldFps = Get-VxProp $ctx 'TestLabFps'; $oldSeed = Get-VxProp $ctx 'TestLabSeed'
        $ctx.TunerSimFps = $true
        $ctx.TestLabFps = Get-VxTunerSimFps $s
        $ctx.TestLabSeed = [int](([string]$s.id).GetHashCode() % 9000 + 1000 + $n * 7 + $(if ($phase -eq 'after') { 3 } else { 0 }))
        if ($ctx.TestLabSeed -lt 0) { $ctx.TestLabSeed = -$ctx.TestLabSeed }
    }
    try {
        if ($hasLab) { $run = (Invoke-VxLabBenchJob $bp).run }
        elseif ($ctx.Simulate) { $run = New-VxTunerFakeRun $s $bp ([double]$ctx.TestLabFps) }
        else { throw 'Das Gaming Lab fehlt in dieser VELOX-Version – Messen geht hier nicht.' }
    } finally {
        if ($restoreFps) { $ctx.TestLabFps = $oldFps; $ctx.TestLabSeed = $oldSeed; $ctx.Remove('TunerSimFps') }
    }
    $sum = ConvertTo-VxTunerRunSummary $run
    $result = [ordered]@{ run = $sum; compare = $null; decision = $null; valuesCheck = $null }
    if ($phase -eq 'before') {
        if ($null -ne $cur -and $null -eq (Get-VxProp $cur 'after') -and @($cur.changeIds).Count -eq 0) { $cur['before'] = [string]$run.id; $cur['beforeRun'] = $sum }
        elseif ($null -ne $cur -and $null -eq (Get-VxProp $cur 'after')) { $cur['before'] = [string]$run.id; $cur['beforeRun'] = $sum }
        else { $s['pendingBefore'] = [string]$run.id; $s['pendingBeforeRun'] = $sum }
        Add-VxTunerHistory $s ('VORHER gemessen: Ø {0} FPS' -f (Format-VxNumber ([double]$sum.avgFps) 1))
    } else {
        $cur['after'] = [string]$run.id
        $cur['afterRun'] = $sum
        $beforeFull = $null
        if ($cur.before -and $hasLab) { $beforeFull = Get-VxLabRun ([string]$cur.before) }
        if ($null -eq $beforeFull -and $null -ne (Get-VxProp $cur 'beforeRunFull')) { $beforeFull = $cur.beforeRunFull }
        if ($null -ne $beforeFull) {
            if ($hasLab) { $cmp = Compare-VxLabRuns $beforeFull $run } else { $cmp = Compare-VxTunerFakeRuns $beforeFull $run }
            $cur['compare'] = $cmp
            $result.compare = $cmp
        } else { Write-VxLog 'warn' 'Keine VORHER-Messung – VELOX kann diese Runde nicht vergleichen.' }
        $cur['valuesCheck'] = Get-VxTunerValuesCheck $s
        $result.valuesCheck = $cur.valuesCheck
        $dec = Get-VxTunerDecisionFor $s $cur
        $cur['decision'] = $dec
        $result.decision = $dec
        $s['status'] = 'measured'
        Add-VxTunerHistory $s ('Runde {0} NACHHER gemessen: {1}' -f $cur.n, [string](Get-VxProp $cur.compare 'text' 'ohne Vergleich'))
        Update-VxTunerProfile $s 'measure' ([string](Get-VxProp $cur.compare 'text' 'gemessen'))
    }
    if ($null -ne $cur) { $rounds[$rounds.Count - 1] = $cur; $s['rounds'] = $rounds.ToArray() }
    Save-VxTunerSession $s
    Set-VxProgress 1 'Fertig'
    $result['session'] = Get-VxTunerSessionDto $s
    return $result
}

function ConvertTo-VxTunerRunSummary($Run) {
    $st = Get-VxProp $Run 'stats'
    return [ordered]@{ id = [string]$Run.id; created = [string]$Run.created; seconds = [int](Get-VxProp $Run 'seconds' 0); simulated = [bool](Get-VxProp $Run 'simulated' $false)
        avgFps = [math]::Round([double](Get-VxProp $st 'avgFps' 0), 1); low1 = [math]::Round([double](Get-VxProp $st 'low1' 0), 1); low01 = [math]::Round([double](Get-VxProp $st 'low01' 0), 1)
        stutters = [int](Get-VxProp $st 'stutters' 0); frames = [int](Get-VxProp $st 'frames' 0) }
}

# Testmodus FPS level: 118 FPS stock; every active change that makes the game cheaper adds a bit,
# every change that makes it more expensive costs a bit (only for the made-up frames).
function Get-VxTunerSimFps($S) {
    $sch = $null
    if ($S.schemaId) { $sch = Get-VxTunerGame ([string]$S.schemaId) }
    $f = 1.0
    foreach ($c in @(Get-VxTunerActiveChanges $S)) {
        if ([string]$c.kind -ne 'file' -or $null -eq $sch) { continue }
        $kd = Get-VxTunerKeyDef $sch ([string]$c.config) ([string]$c.key)
        if ($null -eq $kd) { continue }
        $a = Get-VxTunerCostRank $kd ([string]$c.from); $b = Get-VxTunerCostRank $kd ([string]$c.to)
        $imp = [int](Get-VxProp $kd 'impact' 1)
        if ($b -lt $a) { $f += 0.022 * $imp } elseif ($b -gt $a) { $f -= 0.018 * $imp }
    }
    if ($f -gt 1.35) { $f = 1.35 }
    if ($f -lt 0.7) { $f = 0.7 }
    return [math]::Round(118.0 * $f, 1)
}

# Only when core/Lab.ps1 is missing (Testmodus): a plausible run without frames.
function New-VxTunerFakeRun($S, $Bp, [double]$Fps) {
    if ($Fps -le 0) { $Fps = 118 }
    $seg = @(); $segL = @()
    for ($i = 0; $i -lt 6; $i++) { $seg += [math]::Round($Fps * (1 + 0.01 * (($i % 3) - 1)), 1); $segL += [math]::Round($Fps * 0.72, 1) }
    return [ordered]@{ id = ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)); created = (Get-VxNowIso); simulated = $true; seconds = $Bp.seconds; tag = $Bp.tag
        game = [ordered]@{ name = $Bp.name; exe = $Bp.exe }; stats = [ordered]@{ frames = [int]($Fps * $Bp.seconds); avgFps = $Fps; low1 = [math]::Round($Fps * 0.72, 1); low01 = [math]::Round($Fps * 0.55, 1); stutters = 2; segFps = $seg; segLow1 = $segL; durationSec = $Bp.seconds } }
}

function Compare-VxTunerFakeRuns($A, $B) {
    $d = 0.0
    if ([double]$A.stats.avgFps -gt 0) { $d = 100.0 * ([double]$B.stats.avgFps - [double]$A.stats.avgFps) / [double]$A.stats.avgFps }
    $sig = [math]::Abs($d) -gt 2
    $v = 'same'; if ($sig -and $d -gt 0) { $v = 'better' } elseif ($sig) { $v = 'worse' }
    return [ordered]@{ verdict = $v; text = ('Testmodus: {0} % (Beispieldaten).' -f (Format-VxNumber $d 1)); metrics = @([ordered]@{ id = 'avgFps'; label = 'Ø FPS'; before = $A.stats.avgFps; after = $B.stats.avgFps; diffPct = [math]::Round($d, 1); noisePct = 2.0; significant = $sig; better = $(if ($sig) { $d -gt 0 } else { $null }) }); notes = @('Testmodus: Beispieldaten, keine echte Messung.'); before = $A.id; after = $B.id }
}

# After the game restarted: are the values VELOX wrote still in the file? (Some games reset them.)
function Get-VxTunerValuesCheck($S) {
    $fs = Get-VxTunerFs
    $sch = $null
    if ($S.schemaId) { $sch = Get-VxTunerGame ([string]$S.schemaId) }
    $kept = 0; $reset = New-Object System.Collections.ArrayList
    foreach ($c in @(Get-VxTunerActiveChanges $S | Where-Object { $_.kind -eq 'file' })) {
        $acfg = @($S.analysis.configs | Where-Object { [string]$_.id -eq [string]$c.config })[0]
        if ($null -eq $acfg -or -not $acfg.path) { continue }
        try {
            $f = Read-VxTunerFile $fs ([string]$acfg.path)
            $txt = (ConvertFrom-VxTunerBytes $f.bytes).text
            $v = (Read-VxTunerTextValues $txt ([string]$acfg.format) ([string[]]@([string]$c.key)))[[string]$c.key]
            $kd = Get-VxTunerKeyDef $sch ([string]$c.config) ([string]$c.key)
            if ($null -ne $v -and (Test-VxTunerSameValue $kd $v ([string]$c.to))) { $kept++ } else { [void]$reset.Add([ordered]@{ id = $c.id; label = $c.label; now = $v }) }
        } catch { $null = $_ }
    }
    if ($reset.Count -gt 0) { Write-VxLog 'warn' ('Das Spiel hat {0} Werte zurückgesetzt: {1}.' -f $reset.Count, ((@($reset | ForEach-Object { $_.label })) -join ', ')) }
    return [ordered]@{ kept = $kept; reset = $reset.ToArray() }
}

# ================================================================== /api/tuner/*

function Invoke-VxTunerApi($Context, [string]$Method, [string]$Path) {
    $req = $Context.Request
    if ($Method -eq 'GET' -and $Path -eq '/api/tuner/state') { Send-VxJson $Context 200 (Get-VxTunerStateDto); return }
    $m = [regex]::Match($Path, '^/api/tuner/session/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$')
    if ($m.Success -and $Method -eq 'GET') {
        $s = Get-VxTunerSession $m.Groups[1].Value
        if ($null -eq $s) { Send-VxError $Context 404 'Sitzung nicht gefunden.'; return }
        Send-VxJson $Context 200 (Get-VxTunerSessionDto $s)
        return
    }
    if ($Method -eq 'POST' -and $Path -eq '/api/tuner/profile') {
        $body = Read-VxBody $req
        $key = [string](Get-VxProp $body 'key' '')
        $name = ([string](Get-VxProp $body 'name' '')).Trim()
        $name = [regex]::Replace($name, '[\x00-\x1F<>]', '')
        if ($name.Length -lt 1 -or $name.Length -gt 40) { Send-VxError $Context 400 'Der Profilname muss 1 bis 40 Zeichen lang sein.'; return }
        $p = Get-VxTunerProfiles
        if (-not $p.games.ContainsKey($key)) { Send-VxError $Context 404 'Profil nicht gefunden.'; return }
        $p.games[$key]['name'] = $name
        Save-VxTunerProfiles $p
        Send-VxJson $Context 200 (Get-VxTunerStateDto)
        return
    }
    Send-VxError $Context 404 'Unbekannter API-Pfad.'
}
