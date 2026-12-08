# VELOX - core/Presets.ps1
# Presets & KI: the preset construction kit of data/presets.json (schema 2, docs/ARCHITECTURE.md
# section 4). A preset = one "base" (Sicherer Boost, Gaming Max, Esport, Laptop & Akku - each a strict
# superset of the one it "extends") plus any "addon" (Datenschutz, Streamer-Modus, FiveM / GTA V,
# Feinschliff, Aufräumen). Written as a key: "competitive+privacy+clean" (base first, add-ons in
# catalog order). Preset ids of VELOX 1.x ("ultimate", "streaming", ...) map through "legacy", KI goals
# through "goals". ui/js/pages/presets.js resolves exactly the same way (composePreset).
# Only function definitions.

# The whole presets.json (features, goals, legacy, presets), read once per catalog.
function Get-VxPresetDoc {
    $ctx = $global:VxCtx
    $cat = $ctx.Catalog
    if ($null -eq $cat) { return $null }
    if ($cat -is [System.Collections.IDictionary] -and $cat.Contains('presetDoc')) { return $cat.presetDoc }
    $doc = $null
    try {
        $pf = [IO.Path]::Combine([string]$ctx.DataDir, 'presets.json')
        if ([IO.File]::Exists($pf)) { $doc = Read-VxJsonFile $pf }
    } catch { $doc = $null }
    if ($cat -is [System.Collections.IDictionary]) { $cat.presetDoc = $doc }
    return $doc
}

function Get-VxPresetEntry([string]$Id) {
    foreach ($p in @($global:VxCtx.Catalog.presets)) { if ($null -ne $p -and [string](Get-VxProp $p 'id') -eq $Id) { return $p } }
    return $null
}

function Get-VxPresetType($Entry) {
    $t = [string](Get-VxProp $Entry 'type' '')
    if ($t) { return $t }
    # schema 1 (VELOX <= 1.4): every preset was a complete package
    return 'base'
}

# Normalises a preset key ("gaming+fivem", a legacy id like "ultimate", a KI goal with -Goal) to
# @{ key; base; addons; legacy }; $null when nothing fits.
function ConvertTo-VxPresetKey([string]$Key, [switch]$Goal) {
    $doc = Get-VxPresetDoc
    $k = ([string]$Key).Trim()
    if ($k.StartsWith('preset:')) { $k = $k.Substring(7) }
    $legacy = $false
    if ($Goal) {
        $g = Get-VxProp (Get-VxProp $doc 'goals') $k
        if ($g) { $k = [string]$g } elseif ($k -eq 'balanced') { $k = 'safe' }
    }
    $tok = @($k -split '\+' | Where-Object { $_ })
    if ($tok.Count -eq 0) { return $null }
    $first = Get-VxPresetEntry $tok[0]
    if ($null -eq $first -or (Get-VxPresetType $first) -ne 'base') {
        $map = Get-VxProp (Get-VxProp $doc 'legacy') $k
        if (-not $map) { return $null }
        $legacy = $true
        $tok = @(([string]$map) -split '\+' | Where-Object { $_ })
        $first = Get-VxPresetEntry $tok[0]
        if ($null -eq $first -or (Get-VxPresetType $first) -ne 'base') { return $null }
    }
    $want = @{}
    foreach ($t in @($tok | Select-Object -Skip 1)) {
        $e = Get-VxPresetEntry $t
        if ($null -ne $e -and (Get-VxPresetType $e) -eq 'addon') { $want[$t] = $true }
    }
    # add-ons in catalog order, so the same choice always gives the same key and the same apply order
    $addons = @(@($global:VxCtx.Catalog.presets) | Where-Object { $want.ContainsKey([string](Get-VxProp $_ 'id')) } | ForEach-Object { [string]$_.id })
    $norm = (@([string]$first.id) + $addons) -join '+'
    return @{ key = $norm; base = [string]$first.id; addons = $addons; legacy = $legacy }
}

# "Esport + Datenschutz + Aufräumen"
function Get-VxPresetName([string]$Key) {
    $k = ConvertTo-VxPresetKey $Key
    if ($null -eq $k) { return $Key }
    return ((@($k.base) + @($k.addons) | ForEach-Object { [string](Get-VxPresetEntry $_).name }) -join ' + ')
}

# Resolves a preset key to the tweaks it applies. With a profile, tweaks that cost FPS on Ryzen X3D
# CPUs with two chiplets (power plans, core parking) are left out there (x3dSkipped).
# Returns @{ key; name; base; addons; ids; toggles; actions; removes:[ { id; why; by } ]; x3dSkipped; legacy } or $null.
function Resolve-VxPreset([string]$Key, $VxProfile = $null, [switch]$Goal) {
    $k = ConvertTo-VxPresetKey $Key -Goal:$Goal
    if ($null -eq $k) { return $null }
    $list = New-Object System.Collections.Generic.List[string]
    $have = @{}
    foreach ($id in @(@(Get-VxProp (Get-VxPresetEntry $k.base) 'ids' @()) + @($k.addons | ForEach-Object { @(Get-VxProp (Get-VxPresetEntry $_) 'ids' @()) }))) {
        $s = [string]$id
        if ($s -and -not $have.ContainsKey($s)) { $have[$s] = $true; $list.Add($s) }
    }
    $removes = New-Object System.Collections.ArrayList
    $rm = @{}
    foreach ($a in $k.addons) {
        foreach ($r in @(Get-VxProp (Get-VxPresetEntry $a) 'removes' @())) {
            $rid = [string](Get-VxProp $r 'id')
            if (-not $rid -or $rm.ContainsKey($rid)) { continue }
            $rm[$rid] = $true
            [void]$removes.Add([ordered]@{ id = $rid; why = [string](Get-VxProp $r 'why'); by = $a })
        }
    }
    $x3d = @()
    $dual = $false
    if ($null -ne $VxProfile) { $dual = Test-VxDualCcdX3d $VxProfile }
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($id in $list) {
        if ($rm.ContainsKey($id)) { continue }
        $t = Get-VxTweak $id
        if ($null -eq $t) { continue }
        if ($dual -and (Test-VxX3dHostile $t)) { $x3d += $id; continue }
        $ids.Add($id)
    }
    $toggles = @($ids | Where-Object { (Get-VxTweakKind (Get-VxTweak $_)) -ne 'action' })
    $actions = @($ids | Where-Object { (Get-VxTweakKind (Get-VxTweak $_)) -eq 'action' })
    return [ordered]@{
        key = $k.key; name = (Get-VxPresetName $k.key); base = $k.base; addons = $k.addons
        ids = $ids.ToArray(); toggles = $toggles; actions = $actions; removes = $removes.ToArray(); x3dSkipped = $x3d; legacy = $k.legacy
    }
}

# Preset key of a KI goal (data "goals"; gaming -> gaming, privacy -> safe+privacy, ...).
function Get-VxGoalPresetKey([string]$Goal) {
    $k = ConvertTo-VxPresetKey $Goal -Goal
    if ($null -eq $k) { return $null }
    return $k.key
}

# Every base and add-on as a short list for the KI ("which preset fits?"): id | name | type | tagline.
function Get-VxPresetDigest {
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($p in @($global:VxCtx.Catalog.presets)) {
        if ($null -eq $p) { continue }
        $lines.Add(('{0} | {1} | {2} | {3}' -f $p.id, $p.name, (Get-VxPresetType $p), [string](Get-VxProp $p 'tagline' '')))
    }
    return ($lines -join "`n")
}

# For GET /api/bootstrap (presetKit): the parts of presets.json besides the entries.
function Get-VxPresetKitDto {
    $doc = Get-VxPresetDoc
    return [ordered]@{
        version = [int](Get-VxProp $doc 'version' 1)
        features = (Get-VxProp $doc 'features')
        goals = (Get-VxProp $doc 'goals')
        legacy = (Get-VxProp $doc 'legacy')
    }
}
