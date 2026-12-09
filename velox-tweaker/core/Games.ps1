# VELOX - core/Games.ps1
# Spiele v2 (VELOX 4, docs/V4-GAMES.md): game families, multi-signal detection (exe signatures in any
# folder, build/version files, running processes, config folders in the desktop user's profile),
# variants of known games (e.g. a Fortnite client outside the Epic install), the user's own names, logos
# and manual games. The store sources and the game list job stay in core/Extras.ps1; this file adds what
# turns a found exe into "which game is this, which family, which logo". Only function definitions.
#
# Safety: detection only READS (folders, small text files, process names). The only things written are
# VELOX's own files under <data root>\games: overrides.json (names, family choices, manual games),
# known.json (what the last detection saw) and logos\ (validated images the user picked).

# ================================================================== data (data/games)

function Get-VxGamesDataDir {
    $ctx = $global:VxCtx
    $d = [IO.Path]::Combine([string]$ctx.DataDir, 'games')
    if (-not [IO.Directory]::Exists($d)) { $d = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'games') }
    return $d
}

# families.json + boost.json + advice.json. Cached per runspace and folder.
function Get-VxGamesData([switch]$Fresh) {
    $dir = Get-VxGamesDataDir
    $c = $global:VxGamesDataCache
    if (-not $Fresh -and $null -ne $c -and $c.dir -eq $dir) { return $c }
    $fam = ConvertTo-VxHashtable (Read-VxJsonFile ([IO.Path]::Combine($dir, 'families.json')))
    $boost = ConvertTo-VxHashtable (Read-VxJsonFile ([IO.Path]::Combine($dir, 'boost.json')))
    $advice = ConvertTo-VxHashtable (Read-VxJsonFile ([IO.Path]::Combine($dir, 'advice.json')))
    $families = [ordered]@{}
    foreach ($f in @($fam.families)) { $families[[string]$f.id] = $f }
    $c = @{ dir = $dir; families = $families; variants = $fam.variants; boost = $boost; advice = $advice }
    $global:VxGamesDataCache = $c
    return $c
}

function Get-VxGameFamilyDef([string]$Id) {
    $d = Get-VxGamesData
    if ($Id -and $d.families.Contains($Id)) { return $d.families[$Id] }
    return $d.families['generic']
}

function Get-VxGameFamilyIds { return @((Get-VxGamesData).families.Keys | ForEach-Object { [string]$_ }) }

# The family as the UI shows it (badge, name, whether the tuner has a file schema for unknown games of it).
function Get-VxGameFamilyDto([string]$Id) {
    $f = Get-VxGameFamilyDef $Id
    return [ordered]@{ id = [string]$f.id; name = [string]$f.name; short = [string]$f.short; desc = [string]$f.desc; tuner = [bool]$f.tuner }
}

# ================================================================== storage (<data root>\games)

function Get-VxGamesDir([string]$Sub = '') {
    $name = 'games'
    if ($global:VxCtx.Simulate) { $name = 'games-sim' }
    $d = Get-VxDataPath $name
    if ($Sub) { $d = [IO.Path]::Combine($d, $Sub) }
    if (-not [IO.Directory]::Exists($d)) { [void][IO.Directory]::CreateDirectory($d) }
    return $d
}

function Get-VxGameOverrides {
    $f = [IO.Path]::Combine((Get-VxGamesDir), 'overrides.json')
    if ([IO.File]::Exists($f)) {
        try {
            $o = ConvertTo-VxHashtable (Read-VxJsonFile $f)
            if ($o -is [hashtable]) {
                if (-not ($o.games -is [hashtable])) { $o['games'] = @{} }
                $o['manual'] = @(@($o.manual) | Where-Object { $null -ne $_ })
                return $o
            }
        } catch { Write-VxFileLog 'warn' ('Spiele-Anpassungen unlesbar: ' + $_.Exception.Message) }
    }
    return @{ version = 1; games = @{}; manual = @() }
}

function Save-VxGameOverrides($O) {
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxGamesDir), 'overrides.json')) -InputObject $O
}

function Get-VxGameOverride([string]$Id) {
    $o = Get-VxGameOverrides
    if ($o.games.ContainsKey($Id)) { return $o.games[$Id] }
    return $null
}

# What the last detection saw: id -> { name, exe, path, source, family, familyGame, project, projects[] }.
# The tuner builds the schema of a game of a known family from this (core/Tuner.ps1 Get-VxTunerGame).
function Get-VxGameKnown {
    $f = [IO.Path]::Combine((Get-VxGamesDir), 'known.json')
    if ([IO.File]::Exists($f)) {
        try { $k = ConvertTo-VxHashtable (Read-VxJsonFile $f); if ($k -is [hashtable]) { return $k } } catch { $null = $_ }
    }
    return @{}
}

function Save-VxGameKnown($Entries) {
    try {
        $k = @{}
        foreach ($e in @($Entries)) {
            if ($null -eq $e -or -not [string]$e.id) { continue }
            $k[[string]$e.id] = @{
                id = [string]$e.id; name = [string](Get-VxProp $e 'autoName' $e.name); exe = [string]$e.exe; path = [string]$e.path; source = [string]$e.source
                family = [string](Get-VxProp $e 'family' 'generic'); familyGame = [string](Get-VxProp $e 'familyGame' '')
                project = [string](Get-VxProp (Get-VxProp $e 'config') 'project' ''); projects = @(Get-VxProp (Get-VxProp $e 'config') 'projects' @())
            }
        }
        Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxGamesDir), 'known.json')) -InputObject $k
    } catch { Write-VxFileLog 'warn' ('Spiele-Liste nicht gemerkt: ' + $_.Exception.Message) }
}

function Get-VxGameIdFor([string]$Path) { return (Get-VxShortHash $Path.ToLowerInvariant()) }

# ================================================================== path helpers (Windows syntax)

function Get-VxWinParent([string]$Path) {
    $p = ([string]$Path).TrimEnd('\')
    $i = $p.LastIndexOf('\')
    if ($i -le 2 -and $p -match '^[A-Za-z]:') { return $null }
    if ($i -le 0) { return $null }
    return $p.Substring(0, $i)
}

# The folders above a path, nearest first: @( 'D:\a\b', 'D:\a', 'D:\' ).
function Get-VxWinAncestors([string]$Path, [int]$Max = 12) {
    $out = New-Object System.Collections.Generic.List[string]
    $p = Get-VxWinParent $Path
    while ($p -and $out.Count -lt $Max) {
        $out.Add($p)
        $p = Get-VxWinParent $p
    }
    return $out.ToArray()
}

function Get-VxWinLeaf([string]$Path) { return (Get-VxPathLeaf ([string]$Path).TrimEnd('\')) }

# Sub folders without junctions / symbolic links (names only). A link could lead the walk out of the
# folder the user has - and VELOX runs elevated - so a reparse point is never followed.
function Get-VxGameSubDirs($Sys, [string]$Dir) {
    $p = Resolve-VxGamePath $Sys $Dir
    if (-not $p) { return @() }
    try {
        $di = New-Object IO.DirectoryInfo($p)
        if (-not $di.Exists) { return @() }
        $out = New-Object System.Collections.Generic.List[string]
        foreach ($d in $di.GetDirectories()) {
            if (($d.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
            $out.Add($d.Name)
            if ($out.Count -ge 600) { break }
        }
        return @($out.ToArray() | Sort-Object)
    } catch { return @() }
}

# ================================================================== family detection (markers)

# One marker of a family: does it hold for this exe? $Ctx = @{ path; dir; stem; ancestors[] }.
function Test-VxGameMarker($Sys, $Marker, $Ctx) {
    $kind = [string]$Marker.kind
    switch ($kind) {
        'exe' { return ((Get-VxPathLeaf $Ctx.path) -like [string]$Marker.glob) }
        'path' { return ($Ctx.path.ToLowerInvariant() -match ([string]$Marker.regex)) }
        'dirAbove' {
            if ($null -eq $Sys) { return $false }
            $n = [int](Get-VxProp $Marker 'levels' 3)
            $dirs = @($Ctx.dir) + @($Ctx.ancestors)
            for ($i = 0; $i -le $n -and $i -lt $dirs.Count; $i++) { if (Test-VxGameDir $Sys (Join-VxWinPath $dirs[$i] ([string]$Marker.name))) { return $true } }
            return $false
        }
        'fileAbove' {
            if ($null -eq $Sys) { return $false }
            $n = [int](Get-VxProp $Marker 'levels' 3)
            $dirs = @($Ctx.dir) + @($Ctx.ancestors)
            for ($i = 0; $i -le $n -and $i -lt $dirs.Count; $i++) { if (Test-VxGameFile $Sys (Join-VxWinPath $dirs[$i] ([string]$Marker.path))) { return $true } }
            return $false
        }
        'fileBeside' { if ($null -eq $Sys) { return $false }; return (Test-VxGameFile $Sys (Join-VxWinPath $Ctx.dir ([string]$Marker.name))) }
        'dirBeside' { if ($null -eq $Sys) { return $false }; return (Test-VxGameDir $Sys (Join-VxWinPath $Ctx.dir (([string]$Marker.name).Replace('{stem}', $Ctx.stem)))) }
    }
    return $false
}

function New-VxGameMarkerCtx([string]$Path) {
    $p = ConvertTo-VxWinPath $Path
    $dir = Get-VxWinParent $p
    return @{ path = $p; dir = $dir; stem = (Get-VxPathStem $p); ancestors = @(Get-VxWinAncestors $dir 10) }
}

# Family scores of an exe: id -> points. $Sys may be $null (then only the exe name and path count).
function Get-VxGameFamilyScores($Sys, [string]$Path) {
    $d = Get-VxGamesData
    $ctx = New-VxGameMarkerCtx $Path
    $scores = [ordered]@{}
    foreach ($id in @($d.families.Keys)) {
        $pts = 0
        foreach ($m in @($d.families[$id].markers)) {
            try { if (Test-VxGameMarker $Sys $m $ctx) { $pts += [int]$m.weight } } catch { $null = $_ }
        }
        if ($pts -gt 0) { $scores[[string]$id] = $pts }
    }
    return $scores
}

function Get-VxGameFamilyByMarkers($Sys, [string]$Path) {
    $best = 'generic'
    $bestPts = 2
    $sc = Get-VxGameFamilyScores $Sys $Path
    foreach ($id in @($sc.Keys)) { if ([int]$sc[$id] -gt $bestPts) { $best = [string]$id; $bestPts = [int]$sc[$id] } }
    return $best
}

# ================================================================== identity: which game, family, variant

# The tuner schema (data/tuner/games) a found exe belongs to, by exe name or game name; $null if none.
function Get-VxGameStaticSchema([string]$Name, [string]$Exe) {
    try { return (Find-VxTunerStaticSchema @{ name = $Name; exe = $Exe }) } catch { return $null }
}

# Title for an install folder: the nearest folder above the exe that is not a technical one (Binaries,
# Win64, Games, Program Files ...). Words of the game's own names ($Skip, e.g. "Fortnite", "CS2") are cut out
# of the folder name ("CS2 Old Build" -> "Old Build"); what is left must say something (not just a version).
function Get-VxGameFolderTitle([string]$Path, [string[]]$Skip = @()) {
    $generic = @{}
    foreach ($g in @((Get-VxGamesData).variants.genericFolders)) { $generic[([string]$g).ToLowerInvariant()] = $true }
    $words = @($Skip | Where-Object { $_ -and ([string]$_).Length -ge 2 } | Sort-Object -Property Length -Descending)
    foreach ($a in @(Get-VxWinAncestors $Path 10)) {
        $leaf = Get-VxWinLeaf $a
        if (-not $leaf -or $leaf -match '^[A-Za-z]:$') { continue }
        if ($generic.ContainsKey($leaf.ToLowerInvariant())) { continue }
        $title = $leaf
        foreach ($w in $words) { $title = [regex]::Replace($title, [regex]::Escape([string]$w), ' ', 'IgnoreCase') }
        $title = ([regex]::Replace($title, '[\s_\-.]+', ' ')).Trim()
        if ($words.Count -gt 0 -and ($title.Length -lt 2 -or $title -match '^[\d ]+$')) { continue }
        if ($words.Count -eq 0) { $title = $leaf }
        return (Format-VxGameName $title)
    }
    return ''
}

# The UE project folder of an exe "<root>\<Project>\Binaries\Win64\<x>-Shipping.exe": its folder name
# is the folder the engine writes the user settings to (%LOCALAPPDATA%\<Project>\Saved\...).
function Get-VxGameProjectNames([string]$Path) {
    $p = ConvertTo-VxWinPath $Path
    $names = New-Object System.Collections.Generic.List[string]
    $m = [regex]::Match($p, '(?i)\\([^\\]+)\\Binaries\\(Win64|WinGDK|Win32)\\[^\\]+$')
    if ($m.Success) { $names.Add($m.Groups[1].Value) }
    $stem = Get-VxPathStem $p
    $stem = [regex]::Replace($stem, '(?i)-(Win64|WinGDK|Win32)-Shipping.*$', '')
    if ($stem -and -not $names.Contains($stem)) { $names.Add($stem) }
    return @($names.ToArray() | Where-Object { $_ -match '^[A-Za-z0-9_][A-Za-z0-9_. -]{0,62}$' -and $_ -notmatch '\.\.' })
}

# Settings folder of the game in the desktop user's profile: @{ project; projects[]; found; path } or $null.
function Get-VxGameConfigHint($Sys, [string]$FamilyId, [string]$Path) {
    $fam = Get-VxGameFamilyDef $FamilyId
    $cfg = Get-VxProp $fam 'config'
    if ([string]$FamilyId -ne 'unreal' -or $null -eq $cfg -or -not [string](Get-VxProp $cfg 'file' '')) { return $null }
    $projects = @(Get-VxGameProjectNames $Path)
    if ($projects.Count -eq 0) { return $null }
    $hint = [ordered]@{ project = $projects[0]; projects = $projects; found = $false; path = '' }
    if ($null -eq $Sys) { return $hint }
    $local = [string](Get-VxProp $Sys.Folders 'localAppData' '')
    if (-not $local) { return $hint }
    foreach ($pr in $projects) {
        foreach ($sub in @($cfg.subdirs)) {
            $p = Join-VxWinPath $local ($pr + '\Saved\Config\' + $sub + '\' + [string]$cfg.file)
            if (Test-VxGameFile $Sys $p) { $hint.project = $pr; $hint.found = $true; $hint.path = $p; return $hint }
        }
    }
    return $hint
}

# Build / version of an engine game from its version file (Engine\Build\Build.version for Unreal).
# @{ engine; branch; game; season } - every value only when the file says so.
function Get-VxGameVersionInfo($Sys, [string]$FamilyId, [string]$Path, [string]$SchemaId) {
    $out = [ordered]@{ engine = ''; branch = ''; game = ''; season = '' }
    if ($null -eq $Sys) { return $out }
    $fam = Get-VxGameFamilyDef $FamilyId
    $v = Get-VxProp $fam 'version'
    if ($null -eq $v -or [string](Get-VxProp $v 'kind' '') -ne 'ue-build-version') { return $out }
    $dirs = @(Get-VxWinAncestors $Path ([int](Get-VxProp $v 'levels' 6)))
    $dirs = @((Get-VxWinParent $Path)) + $dirs
    foreach ($dir in $dirs) {
        if (-not $dir) { continue }
        $f = Join-VxWinPath $dir ([string]$v.file)
        if (-not (Test-VxGameFile $Sys $f)) { continue }
        $txt = Read-VxGameText $Sys $f
        if (-not $txt) { continue }
        try {
            $j = ConvertFrom-VxJsonText $txt
            $ma = Get-VxProp $j 'MajorVersion'; $mi = Get-VxProp $j 'MinorVersion'
            if ($null -ne $ma -and $null -ne $mi) { $out.engine = ('{0}.{1}' -f $ma, $mi) }
            $out.branch = [string](Get-VxProp $j 'BranchName' '')
        } catch { $null = $_ }
        break
    }
    if ($out.branch -and $SchemaId) {
        $vr = (Get-VxGamesData).variants
        foreach ($r in @($vr.branchRules)) {
            if ([string]$r.game -ne $SchemaId) { continue }
            $m = [regex]::Match($out.branch, [string]$r.regex)
            if (-not $m.Success) { continue }
            $txt = [string]$r.format
            for ($i = 1; $i -lt $m.Groups.Count; $i++) { $txt = $txt.Replace(('{' + ($i - 1) + '}'), $m.Groups[$i].Value) }
            $out.game = $txt
            $maj = [string]$m.Groups[1 + [int]$r.major].Value
            $sm = Get-VxProp $vr.seasons $SchemaId
            if ($null -ne $sm -and $maj -and (Test-VxProp $sm $maj)) { $out.season = [string](Get-VxProp $sm $maj) }
            break
        }
    }
    return $out
}

# Fills family, familyGame, variant, version, config hint, detectedBy and a good name into a found game
# ($Raw is the hashtable of Add-VxGameFound). Safe without $Sys (then only names count).
function Resolve-VxGameIdentity($Sys, $Raw) {
    $path = [string]$Raw.path
    $exe = Get-VxPathLeaf $path
    $source = [string]$Raw.source
    $signals = New-Object System.Collections.Generic.List[string]
    foreach ($s in @(Get-VxProp $Raw 'signals' @())) { if ($s -and -not $signals.Contains([string]$s)) { $signals.Add([string]$s) } }
    $stores = @('steam', 'epic', 'gog', 'ubisoft', 'ea', 'battlenet', 'riot', 'xbox', 'rockstar', 'fivem', 'minecraft', 'roblox')
    if ($stores -contains $source) { if (-not $signals.Contains('store:' + $source)) { $signals.Insert(0, 'store:' + $source) } }
    $schema = Get-VxGameStaticSchema ([string]$Raw.name) $exe
    $schemaId = ''
    if ($null -ne $schema) { $schemaId = [string]$schema.id }
    $exeMatch = $false
    if ($null -ne $schema) { foreach ($e in @($schema.match.exe)) { if ($exe.ToLowerInvariant() -like ([string]$e).ToLowerInvariant()) { $exeMatch = $true } } }
    # family: the schema says it; otherwise the markers decide
    $family = ''
    if ($null -ne $schema) { $family = [string](Get-VxProp $schema 'family' '') }
    $scores = Get-VxGameFamilyScores $Sys $path
    if (-not $family) {
        $family = 'generic'
        $bestPts = 2
        foreach ($id in @($scores.Keys)) { if ([int]$scores[$id] -gt $bestPts) { $family = [string]$id; $bestPts = [int]$scores[$id] } }
    }
    if ($exeMatch -or (@($scores.Keys).Count -gt 0 -and [int]$scores[$family] -gt 0)) { if (-not $signals.Contains('exe')) { $signals.Add('exe') } }
    $folderMarkers = 0
    if ($null -ne $Sys -and $family -ne 'generic') {
        $ctx = New-VxGameMarkerCtx $path
        foreach ($m in @((Get-VxGameFamilyDef $family).markers)) { if ([string]$m.kind -ne 'exe' -and [string]$m.kind -ne 'path') { try { if (Test-VxGameMarker $Sys $m $ctx) { $folderMarkers++ } } catch { $null = $_ } } }
    }
    if ($folderMarkers -gt 0 -and -not $signals.Contains('folder')) { $signals.Add('folder') }
    $ver = Get-VxGameVersionInfo $Sys $family $path $schemaId
    if (($ver.engine -or $ver.game) -and -not $signals.Contains('version')) { $signals.Add('version') }
    $cfg = Get-VxGameConfigHint $Sys $family $path
    if ($null -ne $cfg -and $cfg.found -and -not $signals.Contains('config')) { $signals.Add('config') }
    if ([bool](Get-VxProp $Raw 'running' $false) -and -not $signals.Contains('process')) { $signals.Add('process') }
    # variant: a known game outside its store (own folder, older version, community launcher)
    $variant = $null
    $name = [string]$Raw.name
    $autoName = $name
    if ($null -ne $schema -and (@('other', 'manual') -contains $source)) {
        $base = [string]$schema.name
        $skip = @($schemaId, $base, [string]$schema.fullName, ($base -replace '\s', '')) + @(Get-VxGameProjectNames $path)
        $label = Get-VxGameFolderTitle $path $skip
        $max = [int](Get-VxProp (Get-VxGamesData).variants 'labelMaxLength' 24)
        if ($label.Length -gt $max) { $label = $label.Substring(0, $max).Trim() }
        $variant = [ordered]@{ of = $schemaId; baseName = $base; label = $label; version = [string]$ver.game; season = [string]$ver.season; engine = [string]$ver.engine; origin = 'outside-store' }
        $name = $base
        if ($label) { $name += ' – ' + $label }
        $extra = New-Object System.Collections.Generic.List[string]
        if ($ver.season) { $extra.Add([string]$ver.season) }
        if ($ver.game) { $extra.Add('Version ' + $ver.game) }
        if ($extra.Count -gt 0) { $name += (' (' + ($extra -join ', ') + ')') } elseif (-not $label) { $name += ' (eigener Ordner)' }
        $autoName = $name
    } elseif ($null -ne $schema -and $source -eq 'other' -and -not $variant) {
        $name = [string]$schema.name
    }
    # an unknown game found by its exe only: the install folder is a better name than "Foo-Win64-Shipping"
    if ($null -eq $schema -and (@('other', 'manual') -contains $source) -and -not [bool](Get-VxProp $Raw 'nameFromStore' $false)) {
        $stem = Get-VxPathStem $path
        if ($name -eq $stem -or $name -match '(?i)-(Win64|WinGDK|Win32)-Shipping') {
            $t = Get-VxGameFolderTitle $path @(Get-VxGameProjectNames $path)
            if (-not $t) { $t = Get-VxGameFolderTitle $path @() }
            if (-not $t -and $null -ne $cfg) { $t = [string]$cfg.project }
            if ($t) { $name = $t }
            $autoName = $name
        }
    }
    $Raw['name'] = $name
    $Raw['autoName'] = $autoName
    $Raw['family'] = $family
    $Raw['familyGame'] = $schemaId
    $Raw['variant'] = $variant
    $Raw['version'] = $ver
    $Raw['config'] = $cfg
    $Raw['detectedBy'] = $signals.ToArray()
    return $Raw
}

# Key the KI-Spiel-Tuner uses for a game: its own schema, the schema template of its family, or generic.
function Get-VxGameTunerKey([string]$Id, [string]$Family, [string]$SchemaId) {
    if ($SchemaId) { return $SchemaId }
    $f = Get-VxGameFamilyDef $Family
    if ([string](Get-VxProp $f 'tuner' '')) { return ('f-' + [string]$f.id + '-' + $Id) }
    return ('g-' + $Id)
}

# ================================================================== extra sources (added to Get-VxGameSources)

# Exe names that mean "this is a game" regardless of any store: every exe of the tuner schemas
# plus the known game names. Lower case, no path.
function Get-VxGameSignatureExes {
    $h = @{}
    foreach ($k in @((Get-VxKnownExeNames).Keys)) { $h[[string]$k] = $true }
    try {
        $d = Get-VxTunerData
        # the main exe of every schema (not the second entry: that is often a starter such as PlayGTAV.exe)
        foreach ($id in @($d.order)) { $e = @($d.games[$id].match.exe)[0]; if ($e -and ([string]$e) -notmatch '\*') { $h[([string]$e).ToLowerInvariant()] = $true } }
    } catch { $null = $_ }
    return $h
}

function Get-VxGameScanSkipRx {
    return '^(windows|\$recycle\.bin|system volume information|\$windows\.~bt|\$windows\.~ws|windows\.old|recovery|perflogs|msocache|config\.msi|node_modules|\.git|\.svn|__pycache__|winsxs|windowsapps|common files|windowspowershell|reference assemblies|dotnet|nvidia corporation|intel|amd|realtek|microsoft|microsoft shared|windows defender|windows mail|windows media player|windows photo viewer|internet explorer|microsoft office|microsoft onedrive|google|mozilla firefox|adobe|git|nodejs|java|python\d*|packages|cache|temp|tmp|logs?|crashdumps|d3dscache|fonts)$'
}

# Install root of a found game: the folder the BFS must not enter again.
function Get-VxGameInstallRoot([string]$Path) {
    $p = ConvertTo-VxWinPath $Path
    $m = [regex]::Match($p, '(?i)^(.*)\\[^\\]+\\Binaries\\(Win64|WinGDK|Win32)\\[^\\]+$')
    if ($m.Success) { return $m.Groups[1].Value }
    return (Get-VxWinParent $p)
}

# Folders to start the walk from: every fixed drive and the desktop user's own places (Downloads,
# Desktop, Documents, Local\Programs, Local, Roaming) - where community launchers keep their builds.
function Get-VxGameScanRoots($Sys) {
    $roots = New-Object System.Collections.ArrayList
    foreach ($d in @($Sys.Drives)) { if ($d) { [void]$roots.Add(@{ dir = ([string]$d).TrimEnd('\') + '\'; max = 6 }) } }
    $local = [string](Get-VxProp $Sys.Folders 'localAppData' '')
    $roam = [string](Get-VxProp $Sys.Folders 'appData' '')
    $prof = ''
    if ($local) { $prof = Get-VxWinParent (Get-VxWinParent $local) }
    foreach ($sub in @('Downloads', 'Desktop', 'Documents', 'Games', 'Spiele')) { if ($prof) { [void]$roots.Add(@{ dir = (Join-VxWinPath $prof $sub); max = 5 }) } }
    if ($local) { [void]$roots.Add(@{ dir = $local; max = 4 }) }
    if ($roam) { [void]$roots.Add(@{ dir = $roam; max = 3 }) }
    return $roots.ToArray()
}

# Walks the PC's folders (bounded: folder count and time, never into links) and finds games by what
# their folders look like - not by what a store says:
#  - Unreal: "<root>\<Project>\Binaries\Win64\<x>-Shipping.exe" next to an Engine folder / project Content
#  - a known game exe (the names of data/tuner and the game list) anywhere
#  - Unity: "<name>.exe" next to UnityPlayer.dll and "<name>_Data"
function Find-VxSignatureGames($Sys, $Found) {
    $sig = $Sys.SigExes
    if ($null -eq $sig) { $sig = Get-VxGameSignatureExes; $Sys.SigExes = $sig }
    $skipRx = Get-VxGameScanSkipRx
    $owned = @{}
    foreach ($g in @($Found.list)) { $owned[(Get-VxGameInstallRoot ([string]$g.path)).ToLowerInvariant()] = $true }
    $queue = New-Object System.Collections.ArrayList
    foreach ($r in @(Get-VxGameScanRoots $Sys)) { if (Test-VxGameDir $Sys $r.dir) { [void]$queue.Add(@{ dir = $r.dir; depth = 0; max = $r.max }) } }
    $i = 0
    $visited = 0
    $cap = 7000
    $added = 0
    while ($i -lt $queue.Count -and $visited -lt $cap) {
        if (Test-VxGameTimeUp $Sys) { break }
        $q = $queue[$i]
        $i++
        $visited++
        $dir = [string]$q.dir
        $sub = @(Get-VxGameSubDirs $Sys $dir)
        $subLow = @($sub | ForEach-Object { $_.ToLowerInvariant() })
        $covered = $false
        # --- Unreal: the project folder itself, or an install root with project folder(s) + Engine
        $projDirs = New-Object System.Collections.Generic.List[string]
        if ($subLow -contains 'binaries') { $projDirs.Add($dir) }
        if ($subLow -contains 'engine' -or $subLow -contains 'binaries') {
            foreach ($s in $sub) { if ($s.ToLowerInvariant() -ne 'engine' -and $s.ToLowerInvariant() -ne 'binaries' -and $s.ToLowerInvariant() -notmatch $skipRx) { $projDirs.Add((Join-VxWinPath $dir $s)) } }
        }
        foreach ($pd in $projDirs) {
            foreach ($plat in @('Win64', 'WinGDK', 'Win32')) {
                $bin = Join-VxWinPath $pd ('Binaries\' + $plat)
                foreach ($f in @(Get-VxGameFiles $Sys $bin '*-Shipping*.exe')) {
                    if (Test-VxNonGameExe ($f.name -replace '(?i)-(Win64|WinGDK|Win32)-Shipping.*$', '')) { continue }
                    # the anti-cheat / crash helpers next to the game: only the main shipping exe counts
                    if ($f.name -match '(?i)_(EAC|BE|EOS)[^.]*\.exe$|crashreport|launcher') { continue }
                    $exePath = Join-VxWinPath $bin $f.name
                    if ($Found.seen.ContainsKey($exePath.ToLowerInvariant())) { $covered = $true; continue }
                    $nm = Get-VxPathStem $f.name
                    if (Add-VxGameFound $Found $Sys $nm $exePath 'other' @{ }) { $added++; $Found.list[$Found.list.Count - 1]['signals'] = @('dir-scan') }
                    $covered = $true
                }
            }
        }
        # --- known exe names and Unity games in this folder
        if (-not $covered) {
            $exes = @(Get-VxGameFiles $Sys $dir '*.exe')
            $hasUnity = ($exes.Count -gt 0 -and (Test-VxGameFile $Sys (Join-VxWinPath $dir 'UnityPlayer.dll')))
            foreach ($f in $exes) {
                $lowName = ([string]$f.name).ToLowerInvariant()
                $hit = $sig.ContainsKey($lowName)
                if (-not $hit -and $hasUnity -and ($subLow -contains (([string](Get-VxPathStem $f.name)).ToLowerInvariant() + '_data'))) { $hit = $true }
                if (-not $hit -or (Test-VxNonGameExe $f.name)) { continue }
                $exePath = Join-VxWinPath $dir $f.name
                if ($Found.seen.ContainsKey($exePath.ToLowerInvariant())) { $covered = $true; continue }
                $nm = Get-VxPathStem $f.name
                if (Add-VxGameFound $Found $Sys $nm $exePath 'other' @{ }) { $added++; $Found.list[$Found.list.Count - 1]['signals'] = @('dir-scan'); $covered = $true }
            }
        }
        if ($covered) { continue }
        if ($owned.ContainsKey($dir.ToLowerInvariant())) { continue }
        $childDepth = [int]$q.depth + 1
        if ($childDepth -gt [int]$q.max) { continue }
        foreach ($s in $sub) {
            if ($s.ToLowerInvariant() -match $skipRx) { continue }
            if ($q.depth -eq 0 -and $s -match '^(?i)users$') { continue }
            [void]$queue.Add(@{ dir = (Join-VxWinPath $dir $s); depth = $childDepth; max = $q.max })
        }
    }
    $Sys.ScanStats = @{ dirs = $visited; added = $added; truncated = ($i -lt $queue.Count) }
}

# Running processes of games (no store, no window needed): the exe is a game signature or an Unreal
# shipping build outside the Windows folder.
function Find-VxSignatureProcesses($Sys, $Found) {
    $sig = $Sys.SigExes
    if ($null -eq $sig) { $sig = Get-VxGameSignatureExes; $Sys.SigExes = $sig }
    $win = ([string]$Sys.Folders.systemRoot).TrimEnd('\').ToLowerInvariant()
    $procs = @()
    if ($null -ne $Sys.Processes) { $procs = @(@($Sys.Processes) | ForEach-Object { @{ name = [string](Get-VxProp $_ 'name'); path = [string](Get-VxProp $_ 'path') } }) }
    elseif ($Sys.Real) {
        $list = New-Object System.Collections.ArrayList
        foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
            if (Test-VxGameTimeUp $Sys) { break }
            try { $pp = [string]$p.Path; if ($pp) { [void]$list.Add(@{ name = $p.ProcessName; path = $pp }) } } catch { $null = $_ } finally { try { $p.Dispose() } catch { $null = $_ } }
        }
        $procs = @($list.ToArray())
    }
    foreach ($p in $procs) {
        $path = ConvertTo-VxWinPath ([string]$p.path)
        if (-not $path -or ($win -and $path.ToLowerInvariant().StartsWith($win + '\')) -or $path.ToLowerInvariant().Contains('\velox')) { continue }
        $leaf = (Get-VxPathLeaf $path).ToLowerInvariant()
        if (Test-VxNonGameExe $leaf) { continue }
        $isGame = ($sig.ContainsKey($leaf) -or $leaf -match '-(win64|wingdk|win32)-shipping(_[a-z0-9]+)?\.exe$')
        if (-not $isGame) { continue }
        $key = $path.ToLowerInvariant()
        if ($Found.seen.ContainsKey($key)) {
            foreach ($g in $Found.list) { if (([string]$g.path).ToLowerInvariant() -eq $key) { $g.running = $true } }
            continue
        }
        if (Add-VxGameFound $Found $Sys (Get-VxPathStem $path) $path 'other' @{ running = $true }) { $Found.list[$Found.list.Count - 1]['signals'] = @('process') }
    }
}

# ================================================================== entries: overrides on top of the detection

function Get-VxGameFamilyLabel([string]$Id) { return [string](Get-VxGameFamilyDef $Id).name }

# Applies the user's own choices (name, family, base game, hidden) on top of what the detection found.
# Always starts from the automatic values (autoName / autoFamily / autoFamilyGame), so it can be run again.
function Merge-VxGameOverrides($E, $O = $null) {
    if ($null -eq $O) { $O = Get-VxGameOverrides }
    $id = [string]$E.id
    $ov = $null
    if ($O.games.ContainsKey($id)) { $ov = $O.games[$id] }
    $E['name'] = [string](Get-VxProp $E 'autoName' $E.name)
    $E['family'] = [string](Get-VxProp $E 'autoFamily' (Get-VxProp $E 'family' 'generic'))
    $E['familyGame'] = [string](Get-VxProp $E 'autoFamilyGame' (Get-VxProp $E 'familyGame' ''))
    $E['own'] = [ordered]@{ name = $false; logo = $false; family = $false }
    $E['hidden'] = $false
    if ($null -ne $ov) {
        $n = [string](Get-VxProp $ov 'name' '')
        if ($n) { $E['name'] = $n; $E['own'].name = $true }
        $fam = [string](Get-VxProp $ov 'family' '')
        if ($fam -and (Get-VxGameFamilyIds) -contains $fam) {
            $E['own'].family = $true
            if ($fam -ne [string]$E.family) {
                $E['family'] = $fam
                try { $E['config'] = Get-VxGameConfigHint (Get-VxGameSystem) $fam ([string]$E.path) } catch { $E['config'] = $null }
            }
            $fg = [string](Get-VxProp $ov 'familyGame' '')
            if ($fg -and $null -ne (Get-VxTunerGame $fg)) { $E['familyGame'] = $fg } elseif (-not $fg) { $E['familyGame'] = '' }
        }
        if ([bool](Get-VxProp $ov 'hidden' $false)) { $E['hidden'] = $true }
        if ([string](Get-VxProp (Get-VxProp $ov 'logo') 'file' '')) { $E['own'].logo = $true }
    }
    $E['familyName'] = Get-VxGameFamilyLabel ([string]$E.family)
    $E['tunerKey'] = Get-VxGameTunerKey $id ([string]$E.family) ([string]$E.familyGame)
    return $E
}

# ================================================================== logos (the user's own images)

# Looks at the first bytes of an image file. @{ ok; type; ext; width; height; reason }. Only formats a
# browser shows as a plain picture; SVG (can carry script) and everything else is refused.
function Get-VxImageInfo([byte[]]$B) {
    $bad = { param([string]$r) return @{ ok = $false; type = ''; ext = ''; width = 0; height = 0; reason = $r } }
    if ($null -eq $B -or $B.Length -lt 24) { return (& $bad 'Die Datei ist leer oder zu klein für ein Bild.') }
    $type = ''; $w = 0; $h = 0
    if ($B[0] -eq 0x89 -and $B[1] -eq 0x50 -and $B[2] -eq 0x4E -and $B[3] -eq 0x47 -and $B[4] -eq 0x0D -and $B[5] -eq 0x0A -and $B[6] -eq 0x1A -and $B[7] -eq 0x0A) {
        $type = 'png'
        $w = ([int]$B[16] -shl 24) -bor ([int]$B[17] -shl 16) -bor ([int]$B[18] -shl 8) -bor [int]$B[19]
        $h = ([int]$B[20] -shl 24) -bor ([int]$B[21] -shl 16) -bor ([int]$B[22] -shl 8) -bor [int]$B[23]
        if ([System.Text.Encoding]::ASCII.GetString($B, 12, 4) -ne 'IHDR') { return (& $bad 'Das PNG-Bild ist beschädigt.') }
    } elseif ($B[0] -eq 0xFF -and $B[1] -eq 0xD8 -and $B[2] -eq 0xFF) {
        $type = 'jpg'
        $i = 2
        while ($i + 9 -lt $B.Length) {
            if ($B[$i] -ne 0xFF) { $i++; continue }
            $m = $B[$i + 1]
            if ($m -eq 0xFF) { $i++; continue }
            if ($m -eq 0xD8 -or ($m -ge 0xD0 -and $m -le 0xD7) -or $m -eq 0x01) { $i += 2; continue }
            $len = ([int]$B[$i + 2] -shl 8) -bor [int]$B[$i + 3]
            if ($m -ge 0xC0 -and $m -le 0xCF -and $m -ne 0xC4 -and $m -ne 0xC8 -and $m -ne 0xCC) {
                $h = ([int]$B[$i + 5] -shl 8) -bor [int]$B[$i + 6]
                $w = ([int]$B[$i + 7] -shl 8) -bor [int]$B[$i + 8]
                break
            }
            if ($len -lt 2) { break }
            $i += 2 + $len
        }
    } elseif ($B[0] -eq 0x47 -and $B[1] -eq 0x49 -and $B[2] -eq 0x46 -and $B[3] -eq 0x38) {
        $type = 'gif'
        $w = [int]$B[6] -bor ([int]$B[7] -shl 8); $h = [int]$B[8] -bor ([int]$B[9] -shl 8)
    } elseif ($B[0] -eq 0x42 -and $B[1] -eq 0x4D) {
        $type = 'bmp'
        $w = [BitConverter]::ToInt32($B, 18); $h = [math]::Abs([BitConverter]::ToInt32($B, 22))
    } elseif ($B[0] -eq 0x52 -and $B[1] -eq 0x49 -and $B[2] -eq 0x46 -and $B[3] -eq 0x46 -and [System.Text.Encoding]::ASCII.GetString($B, 8, 4) -eq 'WEBP') {
        $type = 'webp'
        $fc = [System.Text.Encoding]::ASCII.GetString($B, 12, 4)
        if ($fc -eq 'VP8X' -and $B.Length -ge 30) { $w = 1 + ([int]$B[24] -bor ([int]$B[25] -shl 8) -bor ([int]$B[26] -shl 16)); $h = 1 + ([int]$B[27] -bor ([int]$B[28] -shl 8) -bor ([int]$B[29] -shl 16)) }
        elseif ($fc -eq 'VP8L' -and $B.Length -ge 25) { $w = 1 + ((([int]$B[22] -band 0x3F) -shl 8) -bor [int]$B[21]); $h = 1 + ((([int]$B[24] -band 0xF) -shl 10) -bor ([int]$B[23] -shl 2) -bor (([int]$B[22] -band 0xC0) -shr 6)) }
        elseif ($fc -eq 'VP8 ' -and $B.Length -ge 30) { $w = (([int]$B[26] -bor ([int]$B[27] -shl 8)) -band 0x3FFF); $h = (([int]$B[28] -bor ([int]$B[29] -shl 8)) -band 0x3FFF) }
    } elseif ($B[0] -eq 0 -and $B[1] -eq 0 -and $B[2] -eq 1 -and $B[3] -eq 0) {
        $type = 'ico'
        $w = [int]$B[6]; $h = [int]$B[7]
        if ($w -eq 0) { $w = 256 }
        if ($h -eq 0) { $h = 256 }
    } else {
        $head = ''
        try { $head = [System.Text.Encoding]::UTF8.GetString($B, 0, [math]::Min(64, $B.Length)).TrimStart().ToLowerInvariant() } catch { $head = '' }
        if ($head.StartsWith('<svg') -or $head.StartsWith('<?xml') -or $head.StartsWith('<!doctype')) { return (& $bad 'SVG-Dateien nimmt VELOX nicht an (sie können Skripte enthalten). Nimm ein PNG, JPG, GIF, WebP, BMP oder ICO.') }
        return (& $bad 'Das ist kein unterstütztes Bild. Nimm ein PNG, JPG, GIF, WebP, BMP oder ICO.')
    }
    if ($w -lt 16 -or $h -lt 16) { return (& $bad 'Das Bild ist zu klein (mindestens 16 × 16 Pixel).') }
    if ($w -gt 4096 -or $h -gt 4096) { return (& $bad 'Das Bild ist zu groß (höchstens 4096 × 4096 Pixel).') }
    return @{ ok = $true; type = $type; ext = $type; width = $w; height = $h; reason = '' }
}

function Get-VxGameLogoMaxBytes { return 2097152 }

function Get-VxGameLogoFile([string]$Id) {
    $ov = Get-VxGameOverride $Id
    if ($null -eq $ov) { return $null }
    $f = [string](Get-VxProp (Get-VxProp $ov 'logo') 'file' '')
    if (-not $f -or $f -notmatch '^[a-f0-9]{10}-[a-f0-9]{10}\.(png|jpg|gif|bmp|webp|ico)$') { return $null }
    $p = [IO.Path]::Combine((Get-VxGamesDir 'logos'), $f)
    if ([IO.File]::Exists($p)) { return $p }
    return $null
}

# Stores a validated image as the logo of a game. $Source: base64 text (also "data:image/png;base64,...") or a local file path.
function Set-VxGameLogoFrom([string]$Id, [string]$Data, [string]$Path) {
    $bytes = $null
    $max = Get-VxGameLogoMaxBytes
    if ($Data) {
        $b64 = $Data.Trim()
        $m = [regex]::Match($b64, '^data:[a-zA-Z0-9/+.\-]+;base64,')
        if ($m.Success) { $b64 = $b64.Substring($m.Length) }
        if ($b64.Length -gt [int]($max * 1.4 + 64)) { throw 'Das Bild ist zu groß (höchstens 2 MB).' }
        try { $bytes = [Convert]::FromBase64String($b64) } catch { throw 'Das Bild konnte nicht gelesen werden.' }
    } elseif ($Path) {
        $p = $Path.Trim()
        if ($p -notmatch '^[A-Za-z]:\\' -or $p -match '[\*\?"<>|]' -or $p -match '\\\.\.\\') { throw 'Bitte wähle eine Bilddatei von deinem PC (vollständiger Pfad).' }
        $fi = New-Object IO.FileInfo($p)
        if (-not $fi.Exists) { throw 'Diese Bilddatei gibt es nicht.' }
        if (($fi.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Verknüpfungen nimmt VELOX als Bild nicht an – wähle die Datei selbst.' }
        if ($fi.Length -gt $max) { throw 'Das Bild ist zu groß (höchstens 2 MB).' }
        $bytes = [IO.File]::ReadAllBytes($p)
    } else { throw 'Kein Bild übergeben.' }
    if ($bytes.Length -gt $max) { throw 'Das Bild ist zu groß (höchstens 2 MB).' }
    $info = Get-VxImageInfo $bytes
    if (-not $info.ok) { throw $info.reason }
    $sha = Get-VxTunerSha256 $bytes
    $name = $Id + '-' + $sha.Substring(0, 10) + '.' + $info.ext
    $dir = Get-VxGamesDir 'logos'
    # replace an older logo of the same game
    foreach ($old in @([IO.Directory]::GetFiles($dir, ($Id + '-*')))) { try { [IO.File]::Delete($old) } catch { $null = $_ } }
    [IO.File]::WriteAllBytes([IO.Path]::Combine($dir, $name), $bytes)
    $o = Get-VxGameOverrides
    $rec = $o.games[$Id]
    if ($null -eq $rec) { $rec = @{} }
    $rec['logo'] = @{ file = $name; type = $info.type; width = $info.width; height = $info.height; bytes = $bytes.Length; set = (Get-VxNowIso) }
    $o.games[$Id] = $rec
    Save-VxGameOverrides $o
    Register-VxGameOwnLogo $Id
    return $info
}

function Clear-VxGameLogo([string]$Id) {
    $o = Get-VxGameOverrides
    $rec = $o.games[$Id]
    if ($null -eq $rec -or -not $rec.ContainsKey('logo')) { return }
    foreach ($old in @([IO.Directory]::GetFiles((Get-VxGamesDir 'logos'), ($Id + '-*')))) { try { [IO.File]::Delete($old) } catch { $null = $_ } }
    $rec.Remove('logo')
    if ($rec.Count -eq 0) { $o.games.Remove($Id) } else { $o.games[$Id] = $rec }
    Save-VxGameOverrides $o
    $map = Get-VxGameArtMap
    if ($map.ContainsKey($Id)) { $map.Remove($Id); Save-VxGameArtMap }
}

# Puts the own logo into the art map right away, so GET /api/game-art/<id>?kind=icon serves it
# without a new detection (the own logo replaces the launcher cover: it is the user's choice).
function Register-VxGameOwnLogo([string]$Id) {
    $f = Get-VxGameLogoFile $Id
    if (-not $f) { return }
    $map = Get-VxGameArtMap
    $map[$Id] = @{ cover = $null; icon = $f; v = (Get-VxShortHash ($f + '|' + ([IO.File]::GetLastWriteTimeUtc($f)).Ticks)) }
    Save-VxGameArtMap
}

# ================================================================== job game-edit

function Test-VxGameId([string]$Id) { return ($Id -match '^[a-f0-9]{10}$') }

function Get-VxCleanGameName([string]$Name) {
    $n = [regex]::Replace([string]$Name, '[\x00-\x1F<>"\\/|*?:]', ' ')
    $n = ([regex]::Replace($n, '\s+', ' ')).Trim()
    if ($n.Length -gt 60) { $n = $n.Substring(0, 60).Trim() }
    return $n
}

# The entry of one game (from the last detection, else from what VELOX remembers), with overrides applied.
function Get-VxGameEntryById([string]$Id) {
    $ctx = $global:VxCtx
    $hit = $null
    if ($ctx.ContainsKey('GameScan') -and $null -ne $ctx.GameScan) { $hit = @(@($ctx.GameScan.games) | Where-Object { [string]$_.id -eq $Id })[0] }
    if ($null -eq $hit) {
        $k = (Get-VxGameKnown)[$Id]
        if ($null -ne $k -and [string]$k.path) {
            $raw = @{ name = [string]$k.name; path = [string]$k.path; source = [string]$k.source; appid = $null; running = $false; nameFromStore = $true }
            $e = ConvertTo-VxGameEntry (Resolve-VxGameIdentity (Get-VxGameSystem) $raw)
            return $e
        }
        $man = @(@((Get-VxGameOverrides).manual) | Where-Object { [string](Get-VxProp $_ 'id') -eq $Id })[0]
        if ($null -ne $man) {
            $raw = @{ name = [string]$man.name; path = [string]$man.path; source = 'manual'; appid = $null; running = $false; nameFromStore = $true }
            return (ConvertTo-VxGameEntry (Resolve-VxGameIdentity (Get-VxGameSystem) $raw))
        }
        return $null
    }
    $copy = [ordered]@{}
    foreach ($key in @($hit.Keys)) { $copy[$key] = $hit[$key] }
    return (Merge-VxGameOverrides $copy)
}

# Re-applies the overrides to the cached detection (after an edit), without a new search.
function Update-VxGameScanOverrides {
    $ctx = $global:VxCtx
    if (-not ($ctx.ContainsKey('GameScan') -and $null -ne $ctx.GameScan)) { return }
    $o = Get-VxGameOverrides
    foreach ($e in @($ctx.GameScan.games)) { $null = Merge-VxGameOverrides $e $o }
}

# What the UI gets for one game after an edit: the entry + its art.
function Get-VxGameDtoById([string]$Id) {
    $e = Get-VxGameEntryById $Id
    if ($null -eq $e) { return $null }
    $dto = [ordered]@{}
    foreach ($k in @($e.Keys)) { $dto[$k] = $e[$k] }
    $map = Get-VxGameArtMap
    $a = [ordered]@{ cover = $false; icon = $false; shape = $null; v = '' }
    if ($map.ContainsKey($Id)) { $x = $map[$Id]; $a = [ordered]@{ cover = [bool]$x.cover; icon = [bool]$x.icon; shape = $(if ($x.cover -or $x.icon) { 'wide' } else { $null }); v = [string]$x.v } }
    $dto['art'] = $a
    return $dto
}

function Invoke-VxGameEditJob($Params) {
    $ctx = $global:VxCtx
    $op = [string](Get-VxProp $Params 'op' '')
    $id = [string](Get-VxProp $Params 'id' '')
    if (@('add', 'rename', 'logo', 'logo-clear', 'family', 'forget', 'reset') -notcontains $op) { throw 'Unbekannte Aktion.' }
    if ($op -ne 'add' -and -not (Test-VxGameId $id)) { throw 'Ungültiges Spiel.' }
    $o = Get-VxGameOverrides
    $msg = ''
    switch ($op) {
        'rename' {
            $n = Get-VxCleanGameName ([string](Get-VxProp $Params 'name' ''))
            $rec = $o.games[$id]
            if ($null -eq $rec) { $rec = @{} }
            if ($n) { $rec['name'] = $n; $msg = ('Name gespeichert: ' + $n) } else { $rec.Remove('name'); $msg = 'Name zurückgesetzt – VELOX nimmt wieder den erkannten Namen.' }
            if ($rec.Count -eq 0) { $o.games.Remove($id) } else { $o.games[$id] = $rec }
            Save-VxGameOverrides $o
        }
        'logo' {
            $info = Set-VxGameLogoFrom $id ([string](Get-VxProp $Params 'data' '')) ([string](Get-VxProp $Params 'path' ''))
            $msg = ('Logo gespeichert ({0} × {1}, {2}).' -f $info.width, $info.height, $info.type.ToUpperInvariant())
        }
        'logo-clear' { Clear-VxGameLogo $id; $msg = 'Eigenes Logo entfernt.' }
        'family' {
            $fam = [string](Get-VxProp $Params 'family' '')
            $rec = $o.games[$id]
            if ($null -eq $rec) { $rec = @{} }
            if (-not $fam -or $fam -eq 'auto') { $rec.Remove('family'); $rec.Remove('familyGame'); $msg = 'Familie wieder automatisch.' }
            else {
                if ((Get-VxGameFamilyIds) -notcontains $fam) { throw 'Diese Familie kennt VELOX nicht.' }
                $rec['family'] = $fam
                $fg = [string](Get-VxProp $Params 'familyGame' '')
                if ($fg) { if ($null -eq (Get-VxTunerGame $fg)) { throw 'Dieses Basisspiel kennt VELOX nicht.' }; $rec['familyGame'] = $fg } else { $rec.Remove('familyGame') }
                $msg = ('Familie gesetzt: ' + (Get-VxGameFamilyLabel $fam))
            }
            if ($rec.Count -eq 0) { $o.games.Remove($id) } else { $o.games[$id] = $rec }
            Save-VxGameOverrides $o
        }
        'forget' {
            $man = @($o.manual | Where-Object { [string](Get-VxProp $_ 'id') -ne $id })
            if ($man.Count -ne @($o.manual).Count) { $o['manual'] = $man; $msg = 'Spiel aus der Liste entfernt.' }
            else {
                $rec = $o.games[$id]
                if ($null -eq $rec) { $rec = @{} }
                $rec['hidden'] = $true
                $o.games[$id] = $rec
                $msg = 'Spiel ausgeblendet (die Datei auf der Platte bleibt unberührt).'
            }
            Save-VxGameOverrides $o
        }
        'reset' {
            $null = Clear-VxGameLogo $id
            $o = Get-VxGameOverrides
            if ($o.games.ContainsKey($id)) { $o.games.Remove($id) }
            Save-VxGameOverrides $o
            $msg = 'Alle eigenen Einstellungen für dieses Spiel zurückgesetzt.'
        }
        'add' {
            $path = ConvertTo-VxWinPath ([string](Get-VxProp $Params 'path' ''))
            if (-not (Test-VxExePath $path)) { throw 'Bitte wähle eine gültige .exe-Datei (vollständiger Pfad).' }
            $sys = Get-VxGameSystem
            $exists = $false
            if ($null -ne $sys -and -not $sys.Real) { $exists = Test-VxGameFile $sys $path } else { $exists = [IO.File]::Exists($path) }
            if (-not $exists) { throw 'Diese Datei gibt es nicht.' }
            $win = [string]$env:SystemRoot
            if ($null -ne $sys) { $win = [string](Get-VxProp $sys.Folders 'systemRoot' $win) }
            if ($win -and $path.ToLowerInvariant().StartsWith($win.TrimEnd('\').ToLowerInvariant() + '\')) { throw 'Programme aus dem Windows-Ordner sind keine Spiele.' }
            $id = Get-VxGameIdFor $path
            $raw = @{ name = (Get-VxPathStem $path); path = $path; source = 'manual'; appid = $null; running = $false }
            $null = Resolve-VxGameIdentity $sys $raw
            $given = Get-VxCleanGameName ([string](Get-VxProp $Params 'name' ''))
            $rec = @{ id = $id; name = [string]$raw.name; path = $path; added = (Get-VxNowIso) }
            $man = New-Object System.Collections.ArrayList
            foreach ($m in @($o.manual)) { if ([string](Get-VxProp $m 'id') -ne $id) { [void]$man.Add($m) } }
            [void]$man.Add($rec)
            $o['manual'] = $man.ToArray()
            $g = $o.games[$id]
            if ($null -eq $g) { $g = @{} }
            $g.Remove('hidden')
            if ($given) { $g['name'] = $given }
            $fam = [string](Get-VxProp $Params 'family' '')
            if ($fam -and $fam -ne 'auto') {
                if ((Get-VxGameFamilyIds) -notcontains $fam) { throw 'Diese Familie kennt VELOX nicht.' }
                $g['family'] = $fam
            }
            if ($g.Count -gt 0) { $o.games[$id] = $g } elseif ($o.games.ContainsKey($id)) { $o.games.Remove($id) }
            Save-VxGameOverrides $o
            $shown = $(if ($given) { $given } else { [string]$raw.name })
            $msg = ('Hinzugefügt: {0} – erkannt als {1}.' -f $shown, (Get-VxGameFamilyLabel ([string]$raw.family)))
            $ctx.GameScan = $null
        }
    }
    Update-VxGameScanOverrides
    Write-VxLog 'ok' $msg
    $dto = $null
    if ($id) { $dto = Get-VxGameDtoById $id }
    return [ordered]@{ ok = $true; message = $msg; game = $dto }
}

# Settings folders of Unreal games in the user's profile that belong to no game on the list: the game is
# installed but no exe was found (portable build, other drive, removed). Suggests adding it by hand.
function Get-VxGameConfigSuggestions($Sys, $Entries) {
    $out = New-Object System.Collections.ArrayList
    if ($null -eq $Sys) { return @() }
    $local = [string](Get-VxProp $Sys.Folders 'localAppData' '')
    $fam = Get-VxGameFamilyDef 'unreal'
    $cfg = Get-VxProp $fam 'config'
    if (-not $local -or $null -eq $cfg) { return @() }
    $have = @{}
    foreach ($e in @($Entries)) { foreach ($p in @(Get-VxProp (Get-VxProp $e 'config') 'projects' @())) { $have[([string]$p).ToLowerInvariant()] = $true } }
    $skip = '^(microsoft|google|temp|packages|programs|d3dscache|nvidia|amd|intel|crashdumps|epicgameslauncher|unrealengine|unrealenginelauncher|unrealgameengine)$'
    foreach ($d in @(Get-VxGameSubDirs $Sys $local)) {
        if ($have.ContainsKey($d.ToLowerInvariant()) -or $d.ToLowerInvariant() -match $skip) { continue }
        foreach ($sub in @($cfg.subdirs)) {
            $p = Join-VxWinPath $local ($d + '\Saved\Config\' + $sub + '\' + [string]$cfg.file)
            if (Test-VxGameFile $Sys $p) { [void]$out.Add([ordered]@{ project = $d; path = $p; family = 'unreal'; text = ('In deinem Profil liegt die Einstellungsdatei von „' + $d + '“, aber VELOX hat dazu keine .exe gefunden. Füge das Spiel von Hand hinzu.') }); break }
        }
        if ($out.Count -ge 12) { break }
    }
    return $out.ToArray()
}

# ================================================================== data check (tests, tools)

# Strict check of data/games (families, boost, advice) and of the family field of data/tuner. German error strings, empty = ok.
function Test-VxGamesData {
    $errs = New-Object System.Collections.Generic.List[string]
    $d = Get-VxGamesData -Fresh
    $famIds = @($d.families.Keys)
    foreach ($id in $famIds) {
        $f = $d.families[$id]
        if ([string]$f.id -notmatch '^[a-z0-9]{2,16}$') { $errs.Add('families.json: ungültige id ' + $id) }
        foreach ($k in @('name', 'short', 'desc')) { if (-not [string](Get-VxProp $f $k '')) { $errs.Add(('families.json: {0}.{1} fehlt' -f $id, $k)) } }
        foreach ($m in @($f.markers)) {
            $kind = [string]$m.kind
            if (@('exe', 'path', 'dirAbove', 'fileAbove', 'fileBeside', 'dirBeside') -notcontains $kind) { $errs.Add(('families.json: {0}: unbekannte Marke {1}' -f $id, $kind)) }
            if ([int](Get-VxProp $m 'weight' 0) -lt 1 -or [int](Get-VxProp $m 'weight' 0) -gt 5) { $errs.Add(('families.json: {0}: Gewicht 1..5 fehlt' -f $id)) }
            if ($kind -eq 'path') { try { $null = [regex]::new([string]$m.regex) } catch { $errs.Add(('families.json: {0}: ungültiger Ausdruck' -f $id)) } }
            if (@('dirAbove', 'fileAbove') -contains $kind -and ([int](Get-VxProp $m 'levels' 0) -lt 1 -or [int]$m.levels -gt 8)) { $errs.Add(('families.json: {0}: levels 1..8' -f $id)) }
        }
        $t = [string](Get-VxProp $f 'tuner' '')
        if ($t) {
            try { if ($null -eq (Get-VxTunerData).families[$t]) { $errs.Add(('families.json: {0}: Tuner-Schema {1} fehlt in data/tuner/families' -f $id, $t)) } } catch { $errs.Add('families.json: Tuner-Daten unlesbar') }
        }
        if (-not $d.boost.families.ContainsKey([string]$f.boost)) { $errs.Add(('families.json: {0}: Boost-Profil {1} fehlt in boost.json' -f $id, $f.boost)) }
    }
    if ($famIds -notcontains 'generic') { $errs.Add('families.json: Familie generic fehlt') }
    # boost.json
    $b = $d.boost
    $effIds = @{}
    $srcIds = @{}
    foreach ($s in @($b.sources)) {
        $srcIds[[string]$s.id] = $true
        if (-not (Test-VxTunerUrl ([string]$s.url))) { $errs.Add('boost.json: Quelle ohne gültige https-Adresse: ' + $s.id) }
        if (@('official', 'community') -notcontains [string]$s.kind) { $errs.Add('boost.json: Quelle ' + $s.id + ': kind') }
    }
    foreach ($e in @($b.effects)) {
        $id = [string]$e.id
        if ($effIds.ContainsKey($id)) { $errs.Add('boost.json: doppelte Wirkung ' + $id) }
        $effIds[$id] = $true
        if (@('reg', 'config', 'tweaks', 'cache', 'launch', 'qos', 'session', 'advise') -notcontains [string]$e.kind) { $errs.Add(('boost.json: {0}: unbekannte Art {1}' -f $id, $e.kind)) }
        foreach ($k in @('label', 'why', 'effect', 'tradeoff', 'group')) { if (-not [string](Get-VxProp $e $k '')) { $errs.Add(('boost.json: {0}.{1} fehlt' -f $id, $k)) } }
        if (@('safe', 'low', 'medium') -notcontains [string]$e.risk) { $errs.Add(('boost.json: {0}: risk' -f $id)) }
        if ($null -eq (Get-VxProp $e 'reversible') -or $null -eq (Get-VxProp $e 'measurable')) { $errs.Add(('boost.json: {0}: reversible/measurable fehlt' -f $id)) }
        foreach ($s in @(Get-VxProp $e 'sources' @())) { if (-not $srcIds.ContainsKey([string]$s)) { $errs.Add(('boost.json: {0}: unbekannte Quelle {1}' -f $id, $s)) } }
        if ([string]$e.kind -eq 'session' -and ($null -eq $e.rule -or @($e.rule.Keys).Count -eq 0)) { $errs.Add(('boost.json: {0}: rule fehlt' -f $id)) }
        if ([string]$e.kind -eq 'session' -and -not (Get-VxBoostSessionFlag $id)) { $errs.Add(('boost.json: {0}: Regel-Schalter unbekannt' -f $id)) }
        foreach ($w in @((Get-VxProp $e 'when').Keys)) { if (@('exe', 'schema', 'x3d', 'desktop', 'ramMaxGB', 'online') -notcontains [string]$w) { $errs.Add(('boost.json: {0}: unbekannte Bedingung {1}' -f $id, $w)) } }
        if ($e.reversible -eq $false -and [string]$e.kind -ne 'cache') { $errs.Add(('boost.json: {0}: nur Cache-Pflege darf nicht umkehrbar sein' -f $id)) }
    }
    foreach ($fid in @($b.families.Keys)) { foreach ($e in @($b.families[$fid].auto)) { if (-not $effIds.ContainsKey([string]$e)) { $errs.Add(('boost.json: families.{0}.auto: unbekannte Wirkung {1}' -f $fid, $e)) } } }
    $tdata = $null
    try { $tdata = Get-VxTunerData } catch { $null = $_ }
    foreach ($gid in @($b.games.Keys)) {
        if ($null -ne $tdata -and -not $tdata.games.Contains([string]$gid)) { $errs.Add('boost.json: games.' + $gid + ' hat kein Tuner-Schema') }
        foreach ($k in @('add', 'skip')) { foreach ($e in @(Get-VxProp $b.games[$gid] $k @())) { if (-not $effIds.ContainsKey([string]$e)) { $errs.Add(('boost.json: games.{0}.{1}: unbekannte Wirkung {2}' -f $gid, $k, $e)) } } }
    }
    foreach ($a in @($b.appsSuggest)) {
        if ([string]$a.exe -notmatch '^[A-Za-z0-9_. -]{1,64}\.exe$') { $errs.Add('boost.json: appsSuggest: ungültiger Name ' + $a.exe) }
        elseif (Test-VxLabBlockedApp ([string]$a.exe)) { $errs.Add('boost.json: appsSuggest: ' + $a.exe + ' darf nicht pausiert werden') }
        if (@('suspend', 'close') -notcontains [string]$a.mode) { $errs.Add('boost.json: appsSuggest: mode') }
    }
    # advice.json
    $adv = $d.advice
    $ovIds = @{}
    foreach ($o in @($adv.overlays)) {
        if ($ovIds.ContainsKey([string]$o.id)) { $errs.Add('advice.json: doppeltes Overlay ' + $o.id) }
        $ovIds[[string]$o.id] = $true
        foreach ($k in @('name', 'where', 'why')) { if (-not [string](Get-VxProp $o $k '')) { $errs.Add(('advice.json: {0}.{1} fehlt' -f $o.id, $k)) } }
        if (@($o.procs).Count -eq 0) { $errs.Add('advice.json: ' + $o.id + ': procs fehlt') }
        foreach ($p in @($o.procs)) { if ([string]$p -notmatch '^[A-Za-z0-9_. -]+\.exe$') { $errs.Add('advice.json: ungültiger Prozessname ' + $p) } }
        if (@('info', 'warn') -notcontains [string]$o.level) { $errs.Add('advice.json: ' + $o.id + ': level') }
    }
    foreach ($v in @($adv.driver.Keys)) { foreach ($i in @($adv.driver[$v].items)) { foreach ($k in @('id', 'text', 'why')) { if (-not [string](Get-VxProp $i $k '')) { $errs.Add(('advice.json: driver.{0}: {1} fehlt' -f $v, $k)) } } } }
    foreach ($c in @($adv.caches)) {
        if (@('nvidia', 'amd', 'intel', 'any') -notcontains [string]$c.vendor) { $errs.Add('advice.json: ' + $c.id + ': vendor') }
        foreach ($p in @($c.paths)) {
            if ([string]$p -notmatch '^%(LOCALAPPDATA|LOCALLOW|STEAM)%\\' -or [string]$p -match '\.\.' -or [string]$p -notmatch '\\\*$') { $errs.Add(('advice.json: {0}: Pfad nicht erlaubt: {1}' -f $c.id, $p)) }
        }
    }
    # every tuner schema names a known family
    try { foreach ($id in @($tdata.order)) { $fam = [string](Get-VxProp $tdata.games[$id] 'family' ''); if ($famIds -notcontains $fam) { $errs.Add('data/tuner/games/' + $id + '.json: Familie ' + $fam) } } } catch { $null = $_ }
    return $errs.ToArray()
}
