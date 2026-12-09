# VELOX - core/Profile.ps1
# Profil teilen: the current setup as a small, versioned, checksummed .veloxprofile file (or a share code to
# paste into a chat) and the import of such a profile WITH a full, validated diff before anything is applied.
#
#   What a profile holds:   the best matching Grundpaket + Module, the extra tweak ids, the colour theme and the
#                           values of the KI-Spiel-Tuner game profiles. No names, no paths, no hardware, no keys.
#   What an import accepts: only what VELOX knows. Unknown top-level or nested keys, unknown packages / tweak ids /
#                           games / settings and every value a schema does not allow are REJECTED and listed -
#                           the very same rules as a KI plan (Select-VxClaudePlan, ConvertTo-VxTunerPlan); risky
#                           tweaks never come in through a profile. A broken checksum rejects the whole file.
#
#   Get-VxProfileCurrent          the profile of this PC (object, checksummed)
#   ConvertTo-VxShareCode         "VXP1:<deflate+base64>" of a profile / ConvertFrom-VxShareCode back to the JSON text
#   Read-VxProfile                text (file content or share code) -> @{ ok; error; profile }
#   Get-VxProfilePlan             a profile -> the validated diff for THIS PC (read-only)
#   Invoke-VxProfileExportJob     job 'profile-export'  { name }              -> { ok, path, fileName, folder, bytes, asUser, code, summary }
#   Invoke-VxProfilePreviewJob    job 'profile-preview' { text }              -> { ok, error?, plan }
#   Invoke-VxProfileApplyJob      job 'profile-apply'   { text, parts? }      -> { applied, failed, ... }  (journalled)
#   Invoke-VxProfileApi           GET /api/profile/current -> { profile, code, text, summary }
# Only function definitions.

function Get-VxProfileFormat { return 'veloxprofile' }
function Get-VxProfileVersion { return 1 }
function Get-VxProfileMaxBytes { return 262144 }

# ------------------------------------------------------------------ canonical JSON + checksum

function ConvertTo-VxCanonicalString([string]$S) {
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($ch in $S.ToCharArray()) {
        $c = [int]$ch
        if ($ch -eq [char]'"') { [void]$sb.Append('\"') }
        elseif ($ch -eq [char]'\') { [void]$sb.Append('\\') }
        elseif ($c -lt 32) { [void]$sb.Append(('\u{0:x4}' -f $c)) }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

# Keys sorted ordinally, no spaces: the same text for the same data on every PowerShell version.
function ConvertTo-VxCanonicalJson($Value) {
    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { if ($Value) { return 'true' } else { return 'false' } }
    if ($Value -is [string]) { return (ConvertTo-VxCanonicalString $Value) }
    if ($Value -is [datetime]) { return (ConvertTo-VxCanonicalString (ConvertTo-VxIsoText $Value)) }
    if ($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) { return ([double]$Value).ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int16] -or $Value -is [byte]) { return ([long]$Value).ToString([Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [System.Collections.IDictionary]) {
        # (values are indexed directly, never through a function result: that would unroll an empty list into $null)
        $keys = New-Object System.Collections.Generic.List[string]
        foreach ($k in $Value.Keys) { $keys.Add([string]$k) }
        $keys.Sort([StringComparer]::Ordinal)
        $parts = New-Object System.Collections.ArrayList
        foreach ($k in $keys) { [void]$parts.Add((ConvertTo-VxCanonicalString $k) + ':' + (ConvertTo-VxCanonicalJson $Value[$k])) }
        return ('{' + ($parts -join ',') + '}')
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $keys = New-Object System.Collections.Generic.List[string]
        foreach ($p in $Value.PSObject.Properties) { $keys.Add([string]$p.Name) }
        $keys.Sort([StringComparer]::Ordinal)
        $parts = New-Object System.Collections.ArrayList
        foreach ($k in $keys) { [void]$parts.Add((ConvertTo-VxCanonicalString $k) + ':' + (ConvertTo-VxCanonicalJson $Value.PSObject.Properties[$k].Value)) }
        return ('{' + ($parts -join ',') + '}')
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $parts = New-Object System.Collections.ArrayList
        foreach ($x in $Value) { [void]$parts.Add((ConvertTo-VxCanonicalJson $x)) }
        return ('[' + ($parts -join ',') + ']')
    }
    return (ConvertTo-VxCanonicalString ([string]$Value))
}

function Get-VxProfileChecksum($Profile) {
    $copy = [ordered]@{}
    foreach ($k in @(Get-VxProfileKeys $Profile)) { if ($k -ne 'checksum') { $copy[$k] = Get-VxProp $Profile $k } }
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes((ConvertTo-VxCanonicalJson $copy))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $h = $sha.ComputeHash($bytes) } finally { $sha.Dispose() }
    return ('sha256:' + ([BitConverter]::ToString($h).Replace('-', '').ToLowerInvariant()))
}

function Get-VxProfileKeys($O) {
    if ($null -eq $O) { return @() }
    if ($O -is [System.Collections.IDictionary]) { return @($O.Keys | ForEach-Object { [string]$_ }) }
    return @($O.PSObject.Properties | ForEach-Object { [string]$_.Name })
}

# ------------------------------------------------------------------ the current setup

function Get-VxProfileName([string]$Name) {
    $n = [regex]::Replace(([string]$Name).Trim(), '[\x00-\x1F<>\\/:*?"|]', '')
    if ($n.Length -gt 40) { $n = $n.Substring(0, 40).Trim() }
    return $n
}

# The Grundpaket + Module that fit what is switched on best (at least 60 % of it and 5 tweaks), and the applied
# toggles that are not part of it. Returns @{ base; addons; matched; missing; extras }.
function Get-VxProfileComposition {
    $ctx = $global:VxCtx
    $statuses = $ctx.State.statuses
    $isToggle = @{}
    $applied = New-Object System.Collections.Generic.List[string]
    foreach ($t in @($ctx.Catalog.tweaks)) {
        if ((Get-VxTweakKind $t) -ne 'toggle') { continue }
        $isToggle[[string]$t.id] = $true
        if ([string]$statuses[[string]$t.id] -eq 'applied') { $applied.Add([string]$t.id) }
    }
    $entries = @($ctx.Catalog.presets | Where-Object { $null -ne $_ })
    $bases = @($entries | Where-Object { (Get-VxPresetType $_) -eq 'base' })
    $addons = @($entries | Where-Object { (Get-VxPresetType $_) -eq 'addon' })
    # ids of one package = base + modules, minus what a module takes away (the same rule as Resolve-VxPreset, without its
    # per-tweak function calls: 128 combinations are tried, so this has to be quick)
    $best = $null
    $count = [int][math]::Pow(2, $addons.Count)
    foreach ($b in $bases) {
        for ($mask = 0; $mask -lt $count; $mask++) {
            $sel = New-Object System.Collections.Generic.List[string]
            $ids = New-Object System.Collections.Generic.List[string]
            $have = @{}
            foreach ($id in @($b.ids)) { if (-not $have.ContainsKey([string]$id)) { $have[[string]$id] = $true; $ids.Add([string]$id) } }
            $rm = @{}
            for ($i = 0; $i -lt $addons.Count; $i++) {
                if (($mask -band (1 -shl $i)) -eq 0) { continue }
                $sel.Add([string]$addons[$i].id)
                foreach ($id in @($addons[$i].ids)) { if (-not $have.ContainsKey([string]$id)) { $have[[string]$id] = $true; $ids.Add([string]$id) } }
                foreach ($r in @($addons[$i].removes)) { $rm[[string](Get-VxProp $r 'id')] = $true }
            }
            $matched = 0; $missing = 0
            foreach ($id in $ids) {
                if ($rm.ContainsKey($id) -or -not $isToggle.ContainsKey($id)) { continue }
                $st = [string]$statuses[$id]
                if ($st -eq 'na' -or $st -eq '') { continue }
                if ($st -eq 'applied') { $matched++ } else { $missing++ }
            }
            if ($matched -lt 5 -or ($matched / ($matched + $missing)) -lt 0.6) { continue }
            $value = $matched - $missing
            if ($null -eq $best -or $value -gt $best.value -or ($value -eq $best.value -and $sel.Count -lt $best.addons.Count)) {
                $best = @{ value = $value; base = [string]$b.id; addons = @($sel.ToArray()); matched = $matched; missing = $missing }
            }
        }
    }
    if ($null -eq $best) { return @{ base = ''; addons = @(); matched = 0; missing = 0; extras = @($applied | Sort-Object) } }
    $r = Resolve-VxPreset ((@($best.base) + @($best.addons)) -join '+') $ctx.State.profile
    $inComp = @{}
    if ($null -ne $r) { foreach ($id in @($r.toggles)) { $inComp[[string]$id] = $true } }
    $extras = @($applied | Where-Object { -not $inComp.ContainsKey($_) } | Sort-Object)
    return @{ base = $best.base; addons = @($best.addons); matched = $best.matched; missing = $best.missing; extras = $extras }
}

function Get-VxProfileTunerGames {
    $out = New-Object System.Collections.ArrayList
    $p = $null
    try { $p = Get-VxTunerProfiles } catch { return @() }
    foreach ($k in @($p.games.Keys | Sort-Object)) {
        $g = $p.games[$k]
        $sid = [string](Get-VxProp $g 'schemaId' '')
        if (-not $sid -or $k -match '^g-') { continue }
        $schema = Get-VxTunerGame $sid
        if ($null -eq $schema -or [string]$schema.mode -ne 'files') { continue }
        $vals = [ordered]@{}
        $src = Get-VxProp $g 'values'
        foreach ($vk in @($src.Keys | Sort-Object)) { $vals[[string]$vk] = [string]$src[$vk] }
        if ($vals.Count -eq 0) { continue }
        $goal = [string](Get-VxProp $g 'goal' 'balanced')
        if ((Get-VxTunerGoalIds) -notcontains $goal) { $goal = 'balanced' }
        [void]$out.Add([ordered]@{ schemaId = $sid; goal = $goal; values = $vals })
    }
    return $out.ToArray()
}

function Get-VxProfileCurrent([string]$Name = '') {
    $ctx = $global:VxCtx
    $comp = Get-VxProfileComposition
    $th = [ordered]@{ theme = [string]$ctx.Settings.theme }
    if ([string]$ctx.Settings.theme -eq 'custom') { $th['themeColor'] = [string]$ctx.Settings.themeColor }
    $nm = Get-VxProfileName $Name
    if (-not $nm) { $nm = 'Mein VELOX-Profil' }
    $p = [ordered]@{
        format = (Get-VxProfileFormat); version = (Get-VxProfileVersion); app = 'VELOX'; appVersion = [string]$ctx.Version
        created = (Get-Date).ToString('yyyyMMdd'); name = $nm
        setup = [ordered]@{ base = [string]$comp.base; addons = @($comp.addons) }
        tweaks = [ordered]@{ extraIds = @($comp.extras) }
        theme = $th
        tuner = [ordered]@{ games = @(Get-VxProfileTunerGames) }
    }
    $p['checksum'] = Get-VxProfileChecksum $p
    return $p
}

function Get-VxProfileSummary($P) {
    $ts = @(Get-VxProp (Get-VxProp $P 'tuner') 'games' @())
    return [ordered]@{
        name = [string](Get-VxProp $P 'name' ''); base = [string](Get-VxProp (Get-VxProp $P 'setup') 'base' ''); addons = @(Get-VxProp (Get-VxProp $P 'setup') 'addons' @())
        extras = @(Get-VxProp (Get-VxProp $P 'tweaks') 'extraIds' @()).Count; theme = [string](Get-VxProp (Get-VxProp $P 'theme') 'theme' '')
        games = $ts.Count; settings = [int](@($ts | ForEach-Object { @((Get-VxProp $_ 'values' @{}).Keys).Count } | Measure-Object -Sum).Sum)
    }
}

# ------------------------------------------------------------------ share code

function ConvertTo-VxShareCode([string]$Json) {
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Json)
    $ms = New-Object System.IO.MemoryStream
    $ds = New-Object System.IO.Compression.DeflateStream($ms, [System.IO.Compression.CompressionMode]::Compress, $true)
    try { $ds.Write($bytes, 0, $bytes.Length) } finally { $ds.Dispose() }
    $b64 = [Convert]::ToBase64String($ms.ToArray()).Replace('+', '-').Replace('/', '_').TrimEnd('=')
    $ms.Dispose()
    return ('VXP1:' + $b64)
}

# Back to the JSON text; throws a German message for anything that is not a share code of this version.
function ConvertFrom-VxShareCode([string]$Code) {
    $c = ([string]$Code).Trim()
    if ($c -notmatch '^VXP1:([A-Za-z0-9_\-]{8,200000})$') { throw 'Das ist kein VELOX-Profilcode.' }
    $b64 = $Matches[1].Replace('-', '+').Replace('_', '/')
    while ($b64.Length % 4 -ne 0) { $b64 += '=' }
    try { $raw = [Convert]::FromBase64String($b64) } catch { throw 'Der Profilcode ist beschädigt (Base64).' }
    $in = New-Object System.IO.MemoryStream(, $raw)
    $ds = New-Object System.IO.Compression.DeflateStream($in, [System.IO.Compression.CompressionMode]::Decompress)
    $out = New-Object System.IO.MemoryStream
    try {
        $buf = New-Object byte[] 8192
        while ($true) {
            $n = $ds.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $out.Write($buf, 0, $n)
            if ($out.Length -gt (Get-VxProfileMaxBytes)) { throw 'Der Profilcode ist zu groß.' }
        }
    } catch {
        if ([string]$_.Exception.Message -eq 'Der Profilcode ist zu groß.') { throw }
        throw 'Der Profilcode ist beschädigt (Kompression).'
    } finally { $ds.Dispose(); $in.Dispose() }
    if ($out.Length -lt 2) { throw 'Der Profilcode ist unvollständig oder beschädigt.' }
    return ([Text.Encoding]::UTF8.GetString($out.ToArray()))
}

# ------------------------------------------------------------------ reading + validating

# The allowed keys at each level; anything else is an error (so a file cannot smuggle extra data in).
function Test-VxProfileKeys($O, [string[]]$Allowed, [string]$Where) {
    foreach ($k in @(Get-VxProfileKeys $O)) {
        if ($Allowed -cnotcontains $k) { throw ('Unbekannter Schlüssel „{0}“{1}.' -f (Get-VxTunerCleanText $k 40), $Where) }
    }
}

# text = a .veloxprofile file's content or a share code. Never throws: @{ ok; error; profile }.
function Read-VxProfile([string]$Text) {
    $t = ([string]$Text).Trim()
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1).Trim() }
    if (-not $t) { return @{ ok = $false; error = 'Es wurde nichts eingefügt.'; profile = $null } }
    if ([Text.Encoding]::UTF8.GetByteCount($t) -gt (Get-VxProfileMaxBytes)) { return @{ ok = $false; error = 'Die Datei ist zu groß für ein VELOX-Profil.'; profile = $null } }
    try {
        if ($t.StartsWith('VXP1:')) { $t = ConvertFrom-VxShareCode $t }
        elseif (-not $t.StartsWith('{')) { throw 'Das ist weder eine VELOX-Profildatei noch ein Profilcode.' }
        $o = $null
        try { $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText $t) } catch { throw 'Die Datei ist kein gültiges JSON.' }
        if (-not ($o -is [hashtable])) { throw 'Die Datei hat nicht das Format eines VELOX-Profils.' }
        if ([string](Get-VxProp $o 'format' '') -ne (Get-VxProfileFormat)) { throw 'Das ist kein VELOX-Profil (format fehlt oder ist falsch).' }
        $ver = Get-VxProp $o 'version'
        if (-not ($ver -is [int] -or $ver -is [long])) { throw 'Die Profil-Version fehlt.' }
        if ([int]$ver -ne (Get-VxProfileVersion)) { throw ('Dieses Profil hat die Version {0}. Diese VELOX-Version kennt nur Version {1}.' -f $ver, (Get-VxProfileVersion)) }
        Test-VxProfileKeys $o @('format', 'version', 'app', 'appVersion', 'created', 'name', 'setup', 'tweaks', 'theme', 'tuner', 'checksum') ''
        $sum = [string](Get-VxProp $o 'checksum' '')
        if ($sum -cnotmatch '^sha256:[0-9a-f]{64}$') { throw 'Die Prüfsumme fehlt – die Datei wurde verändert oder ist unvollständig.' }
        if ((Get-VxProfileChecksum $o) -ne $sum) { throw 'Die Prüfsumme stimmt nicht – die Datei wurde nach dem Speichern verändert.' }
        foreach ($k in @('setup', 'tweaks', 'theme', 'tuner')) {
            if ((Test-VxProp $o $k) -and -not ((Get-VxProp $o $k) -is [hashtable])) { throw ('„{0}“ hat nicht die erwartete Form.' -f $k) }
        }
        Test-VxProfileKeys (Get-VxProp $o 'setup') @('base', 'addons') ' in „setup“'
        Test-VxProfileKeys (Get-VxProp $o 'tweaks') @('extraIds') ' in „tweaks“'
        Test-VxProfileKeys (Get-VxProp $o 'theme') @('theme', 'themeColor') ' in „theme“'
        Test-VxProfileKeys (Get-VxProp $o 'tuner') @('games') ' in „tuner“'
        $games = @(Get-VxProp (Get-VxProp $o 'tuner') 'games' @())
        if ($games.Count -gt 40) { throw 'Zu viele Spiele im Profil.' }
        foreach ($g in $games) {
            if (-not ($g -is [hashtable])) { throw 'Ein Spiel im Profil hat nicht die erwartete Form.' }
            Test-VxProfileKeys $g @('schemaId', 'goal', 'values') ' bei einem Spiel'
            $vals = Get-VxProp $g 'values'
            if ($null -ne $vals -and -not ($vals -is [hashtable])) { throw 'Die Spiel-Werte haben nicht die erwartete Form.' }
            if ($null -ne $vals -and @($vals.Keys).Count -gt 200) { throw 'Zu viele Spiel-Werte im Profil.' }
        }
        # (indexed directly: a function result would unroll a one-element list into a bare string)
        if ($o.ContainsKey('setup') -and $o['setup'].ContainsKey('addons') -and ($o['setup']['addons'] -is [string] -or $o['setup']['addons'] -is [hashtable])) { throw 'Die Module haben nicht die erwartete Form.' }
        if ($o.ContainsKey('tweaks') -and $o['tweaks'].ContainsKey('extraIds')) {
            $ex = $o['tweaks']['extraIds']
            if ($ex -is [string] -or $ex -is [hashtable]) { throw 'Die Tweak-Liste hat nicht die erwartete Form.' }
            if (@($ex).Count -gt 600) { throw 'Zu viele Tweaks im Profil.' }
        }
        return @{ ok = $true; error = ''; profile = $o }
    } catch {
        return @{ ok = $false; error = (Remove-VxStackText ([string]$_.Exception.Message)); profile = $null }
    }
}

# ------------------------------------------------------------------ the diff for this PC

function New-VxProfileTweakRow($T, [string]$From) {
    return [ordered]@{ id = [string]$T.id; name = [string]$T.name; risk = [string]$T.risk; needs = [string](Get-VxProp $T 'needs' 'none'); desc = [string](Get-VxProp $T 'desc' ''); from = $From }
}

function Get-VxProfileTunerCurrent($Schema) {
    $fs = Get-VxTunerFs
    $cur = @{}
    $any = $false
    foreach ($c in @(Get-VxTunerConfigState $fs $Schema)) {
        if (-not $c.found) { continue }
        try {
            $f = Read-VxTunerFile $fs $c.path
            $dec = ConvertFrom-VxTunerBytes $f.bytes
            if (-not $dec.ok) { continue }
            $keys = [string[]]@($c.cfg.keys | ForEach-Object { [string]$_.key })
            $vals = Read-VxTunerTextValues $dec.text $c.format $keys
            $any = $true
            $cur[[string]$c.id] = $vals
        } catch { $null = $_ }
    }
    return @{ found = $any; values = $cur }
}

# Validates one imported game. Returns @{ schemaId; name; goal; found; changes; same; rejected; wanted = parsed changes for the plan builder }.
function Get-VxProfileTunerPlan($G) {
    $sid = [string](Get-VxProp $G 'schemaId' '')
    $out = [ordered]@{ schemaId = $sid; name = $sid; goal = 'balanced'; found = $false; changes = @(); same = 0; rejected = @(); wanted = @(); ok = $false }
    $schema = Get-VxTunerGame $sid
    if ($null -eq $schema) { $out.rejected = @([ordered]@{ what = (Get-VxTunerCleanText $sid 40); reason = 'Dieses Spiel kennt der KI-Spiel-Tuner nicht.' }); return $out }
    $out.name = [string]$schema.name
    if ([string]$schema.mode -ne 'files') { $out.rejected = @([ordered]@{ what = [string]$schema.name; reason = 'Für dieses Spiel gibt es keine Einstellungsdatei, die VELOX ändern darf.' }); return $out }
    $goal = [string](Get-VxProp $G 'goal' 'balanced')
    if ((Get-VxTunerGoalIds) -notcontains $goal) { $goal = 'balanced' }
    $out.goal = $goal
    $cur = Get-VxProfileTunerCurrent $schema
    $out.found = [bool]$cur.found
    $rej = New-Object System.Collections.ArrayList
    $chg = New-Object System.Collections.ArrayList
    $want = New-Object System.Collections.ArrayList
    $same = 0
    $vals = Get-VxProp $G 'values' @{}
    foreach ($vk in @($vals.Keys | Sort-Object)) {
        $parts = ([string]$vk).Split('|')
        $what = Get-VxTunerCleanText ([string]$vk) 60
        if ($parts.Count -ne 2) { [void]$rej.Add([ordered]@{ what = $what; reason = 'Kein gültiger Einstellungs-Schlüssel.' }); continue }
        $kd = Get-VxTunerKeyDef $schema $parts[0] $parts[1]
        if ($null -eq $kd) { [void]$rej.Add([ordered]@{ what = $what; reason = 'Diese Einstellung ist für dieses Spiel nicht freigegeben.' }); continue }
        $tv = Test-VxTunerValue $kd ([string]$vals[$vk])
        if (-not $tv.ok) { [void]$rej.Add([ordered]@{ what = [string]$kd.label; reason = ('„{0}“ ist kein erlaubter Wert ({1}).' -f (Get-VxTunerCleanText ([string]$vals[$vk]) 30), $tv.reason) }); continue }
        $now = $null
        if ($cur.values.ContainsKey($parts[0]) -and $cur.values[$parts[0]].ContainsKey($parts[1])) { $now = [string]$cur.values[$parts[0]][$parts[1]] }
        if ($null -eq $now) { [void]$rej.Add([ordered]@{ what = [string]$kd.label; reason = 'Steht auf diesem PC (noch) nicht in der Einstellungsdatei des Spiels.' }); continue }
        if (Test-VxTunerSameValue $kd $now $tv.value) { $same++; continue }
        [void]$chg.Add([ordered]@{ config = $parts[0]; key = [string]$kd.key; label = [string]$kd.label; from = $now; to = [string]$tv.value; fromLabel = (Get-VxTunerValueLabel $kd $now); toLabel = (Get-VxTunerValueLabel $kd $tv.value) })
        [void]$want.Add([ordered]@{ key = [string]$kd.key; to = [string]$tv.value; why = 'Aus dem importierten Profil.'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() })
    }
    $out.changes = $chg.ToArray(); $out.same = $same; $out.rejected = $rej.ToArray(); $out.wanted = $want.ToArray(); $out.ok = $true
    return $out
}

function Get-VxProfilePlan($Profile) {
    $ctx = $global:VxCtx
    $rejected = New-Object System.Collections.ArrayList
    $prof = $ctx.State.profile
    $setup = Get-VxProp $Profile 'setup' @{}
    # ---- Grundpaket + Module
    $baseId = [string](Get-VxProp $setup 'base' '')
    $addonIds = @(@(Get-VxProp $setup 'addons' @()) | ForEach-Object { [string]$_ } | Select-Object -Unique)
    $comp = $null
    $baseEntry = $null
    if ($baseId) {
        $baseEntry = Get-VxPresetEntry $baseId
        if ($null -eq $baseEntry -or (Get-VxPresetType $baseEntry) -ne 'base') { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $baseId 40); reason = 'Dieses Grundpaket gibt es nicht.' }); $baseEntry = $null }
    }
    $okAddons = New-Object System.Collections.ArrayList
    foreach ($a in $addonIds) {
        $e = Get-VxPresetEntry $a
        if ($null -eq $e -or (Get-VxPresetType $e) -ne 'addon') { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $a 40); reason = 'Dieses Modul gibt es nicht.' }); continue }
        [void]$okAddons.Add($a)
    }
    if ($null -ne $baseEntry) { $comp = Resolve-VxPreset ((@($baseId) + @($okAddons)) -join '+') $prof }
    elseif ($okAddons.Count -gt 0) { [void]$rejected.Add([ordered]@{ what = 'Module ohne Grundpaket'; reason = 'Module gehören immer zu einem Grundpaket – sie werden nicht einzeln übernommen.' }) }
    $will = New-Object System.Collections.ArrayList
    $done = New-Object System.Collections.ArrayList
    $na = New-Object System.Collections.ArrayList
    $revert = New-Object System.Collections.ArrayList
    $seen = @{}
    $claimed = @{}
    $actionsSkipped = 0
    if ($null -ne $comp) {
        foreach ($id in @($comp.ids)) {
            $t = Get-VxTweak ([string]$id)
            if ($null -eq $t) { continue }
            if ((Get-VxTweakKind $t) -ne 'toggle') { $actionsSkipped++; continue }
            $seen[[string]$id] = $true
            foreach ($k in @(Get-VxTweakTargetKeys $t)) { $claimed[$k] = $true }
            $st = [string]$ctx.State.statuses[[string]$id]
            $row = New-VxProfileTweakRow $t 'package'
            if ($st -eq 'na') { [void]$na.Add($row) } elseif ($st -eq 'applied') { [void]$done.Add($row) } else { [void]$will.Add($row) }
        }
        foreach ($r in @($comp.removes)) {
            $t = Get-VxTweak ([string]$r.id)
            if ($null -ne $t -and [string]$ctx.State.statuses[[string]$r.id] -eq 'applied') { $x = New-VxProfileTweakRow $t 'package'; $x['why'] = [string]$r.why; [void]$revert.Add($x) }
        }
    }
    # ---- extra tweaks: the rules of a KI plan, plus: nothing that fights the package
    $extraIds = @(@(Get-VxProp (Get-VxProp $Profile 'tweaks' @{}) 'extraIds' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    $cand = New-Object System.Collections.ArrayList
    foreach ($id in $extraIds) {
        if ($id -notmatch '^[a-z0-9]+(\.[a-z0-9-]+)+$') { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $id 60); reason = 'Keine gültige Tweak-ID.' }); continue }
        if ($seen.ContainsKey($id)) { continue }
        $t = Get-VxTweak $id
        if ($null -ne $t) {
            $keys = @(Get-VxTweakTargetKeys $t)
            if (@($keys | Where-Object { $claimed.ContainsKey($_) }).Count -gt 0) { [void]$rejected.Add([ordered]@{ what = [string]$t.name; reason = 'Widerspricht dem Grundpaket.' }); continue }
        }
        [void]$cand.Add([ordered]@{ id = $id; reason = '' })
    }
    $sel = Select-VxClaudePlan $cand.ToArray() $false $prof
    foreach ($d in @($sel.dropped)) {
        $m = [regex]::Match([string]$d, '^(\S+) \((.*)\)$')
        if ($m.Success) {
            $t = Get-VxTweak $m.Groups[1].Value
            $nm = $m.Groups[1].Value
            if ($null -ne $t) { $nm = [string]$t.name }
            $why = $m.Groups[2].Value
            if ($why -eq 'riskant') { $why = 'Riskant – riskante Tweaks kommen nie automatisch aus einem Profil.' }
            elseif ($why -eq 'unbekannt') { $why = 'Diesen Tweak kennt diese VELOX-Version nicht.' }
            elseif ($why -eq 'keine Umschalt-Option') { $why = 'Keine Umschalt-Option (einmalige Aktion oder App-Entfernung).' }
            else { $why = ($why.Substring(0, 1).ToUpperInvariant() + $why.Substring(1) + '.') }
            [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $nm 60); reason = $why })
        } else { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText ([string]$d) 60); reason = 'Wird nicht übernommen.' }) }
    }
    $extraCount = 0
    foreach ($p in @($sel.plan)) {
        $t = Get-VxTweak ([string]$p.id)
        $row = New-VxProfileTweakRow $t 'extra'
        $extraCount++
        if ([string]$ctx.State.statuses[[string]$p.id] -eq 'applied') { [void]$done.Add($row) } else { [void]$will.Add($row) }
    }
    # ---- theme
    $theme = $null
    $th = Get-VxProp $Profile 'theme'
    if ($null -ne $th -and [string](Get-VxProp $th 'theme' '')) {
        $tid = [string](Get-VxProp $th 'theme' '')
        $tc = [string](Get-VxProp $th 'themeColor' '')
        if ((Get-VxThemeIds) -cnotcontains $tid) { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $tid 30); reason = 'Dieses Farbthema gibt es nicht.' }) }
        elseif ($tid -eq 'custom' -and -not (Test-VxThemeColor $tc)) { [void]$rejected.Add([ordered]@{ what = 'Eigene Farbe'; reason = 'Die Farbe ist kein gültiger Hex-Wert.' }) }
        else {
            $curId = [string]$ctx.Settings.theme; $curCol = [string]$ctx.Settings.themeColor
            $changed = ($tid -ne $curId) -or ($tid -eq 'custom' -and $tc.ToLowerInvariant() -ne $curCol.ToLowerInvariant())
            $theme = [ordered]@{ theme = $tid; themeColor = $(if ($tid -eq 'custom') { $tc.ToLowerInvariant() } else { '' }); changed = $changed; current = [ordered]@{ theme = $curId; themeColor = $curCol } }
        }
    }
    # ---- Spiel-Tuner
    $tuner = New-Object System.Collections.ArrayList
    $tseen = @{}
    foreach ($g in @(Get-VxProp (Get-VxProp $Profile 'tuner' @{}) 'games' @())) {
        $sid = [string](Get-VxProp $g 'schemaId' '')
        if ($tseen.ContainsKey($sid)) { continue }
        $tseen[$sid] = $true
        [void]$tuner.Add((Get-VxProfileTunerPlan $g))
    }
    $tunerChanges = 0; $tunerRejected = 0
    foreach ($tp in $tuner) { $tunerChanges += @($tp.changes).Count; $tunerRejected += @($tp.rejected).Count }
    $baseOut = $null
    if ($null -ne $baseEntry) { $baseOut = [ordered]@{ id = $baseId; name = [string]$baseEntry.name } }
    return [ordered]@{
        name = [string](Get-VxProp $Profile 'name' ''); created = [string](Get-VxProp $Profile 'created' ''); appVersion = [string](Get-VxProp $Profile 'appVersion' '')
        base = $baseOut; addons = @($okAddons | ForEach-Object { $e = Get-VxPresetEntry $_; [ordered]@{ id = [string]$_; name = [string]$e.name } })
        presetKey = $(if ($null -ne $comp) { [string]$comp.key } else { '' }); presetName = $(if ($null -ne $comp) { [string]$comp.name } else { '' })
        tweaks = [ordered]@{ will = $will.ToArray(); done = $done.ToArray(); na = $na.ToArray(); revert = $revert.ToArray(); extras = $extraCount; actionsSkipped = $actionsSkipped }
        theme = $theme; tuner = $tuner.ToArray(); rejected = $rejected.ToArray()
        counts = [ordered]@{ will = $will.Count; done = $done.Count; na = $na.Count; revert = $revert.Count; tuner = $tunerChanges; theme = $(if ($null -ne $theme -and $theme.changed) { 1 } else { 0 }); rejected = ($rejected.Count + $tunerRejected) }
    }
}

# ------------------------------------------------------------------ jobs

function Invoke-VxProfileExportJob($Params) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.2 'Lese dein Setup …'
    $name = Get-VxProfileName ([string](Get-VxProp $Params 'name' ''))
    $p = Get-VxProfileCurrent $name
    $json = ConvertTo-VxJson $p
    $code = ConvertTo-VxShareCode $json
    Set-VxProgress 0.6 'Speichere die Profildatei im Download-Ordner …'
    $dir = Get-VxDoctorDownloadsDir
    $stem = [regex]::Replace([regex]::Replace([string]$p.name, '[^A-Za-z0-9ÄÖÜäöüß_\- ]', '').Trim(), '[\s\-]+', '-')
    if (-not $stem) { $stem = 'VELOX-Profil' }
    $file = $stem + '.veloxprofile'
    $saved = Save-VxDoctorFileAsUser $json $dir $file
    Write-VxLog 'ok' ('Profil gespeichert: ' + [IO.Path]::GetFileName($saved.path) + ' im Download-Ordner.')
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ ok = $true; path = [string]$saved.path; fileName = [IO.Path]::GetFileName([string]$saved.path); folder = $dir; bytes = [Text.Encoding]::UTF8.GetByteCount($json); asUser = [bool]$saved.asUser; code = $code; summary = (Get-VxProfileSummary $p) }
}

function Invoke-VxProfilePreviewJob($Params) {
    Set-VxProgress 0.2 'Prüfe das Profil …'
    $r = Read-VxProfile ([string](Get-VxProp $Params 'text' ''))
    if (-not $r.ok) { Set-VxProgress 1 'Fertig'; return [ordered]@{ ok = $false; error = [string]$r.error; plan = $null } }
    Set-VxProgress 0.5 'Vergleiche mit deinem PC …'
    $plan = Get-VxProfilePlan $r.profile
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ ok = $true; error = ''; plan = $plan }
}

function Invoke-VxProfileApplyJob($Params) {
    $ctx = $global:VxCtx
    $r = Read-VxProfile ([string](Get-VxProp $Params 'text' ''))
    if (-not $r.ok) { throw [string]$r.error }
    $parts = Get-VxProp $Params 'parts' @{}
    $wantTweaks = [bool](Get-VxProp $parts 'tweaks' $true)
    $wantTheme = [bool](Get-VxProp $parts 'theme' $true)
    $wantTuner = [bool](Get-VxProp $parts 'tuner' $true)
    $plan = Get-VxProfilePlan $r.profile
    $label = [string]$plan.name
    if ($label.Length -gt 52) { $label = $label.Substring(0, 52) }
    $results = @(); $backups = New-Object System.Collections.ArrayList
    $needs = @{}
    $failed = New-Object System.Collections.ArrayList
    $applied = 0
    $report = $null
    $runId = ''
    # ---- the tweaks of the profile are ONE plan of the source "profile" (VELOX 4): the Plan-Motor previews, backs up, applies on + off in
    # ONE journal, verifies and records the run - this function only builds the plan
    if ($wantTweaks -and (@($plan.tweaks.will).Count + @($plan.tweaks.revert).Count) -gt 0) {
        Set-VxProgress 0.05 'Wende die Tweaks des Profils an …'
        $items = New-Object System.Collections.ArrayList
        foreach ($t in @($plan.tweaks.will)) { [void]$items.Add(@{ kind = 'tweak'; id = [string]$t.id; op = 'on' }) }
        foreach ($t in @($plan.tweaks.revert)) { [void]$items.Add(@{ kind = 'tweak'; id = [string]$t.id; op = 'off' }) }
        $report = Invoke-VxPlanApplyJob @{ plan = @{ source = 'profile'; label = $label; ref = $label; items = $items.ToArray() } }
        $runId = [string]$report.runId
        $results = @(@($report.results) | Where-Object { [string]$_.op -eq 'on' })
        foreach ($j in @($report.journalIds)) { [void]$backups.Add([string]$j) }
        foreach ($k in @($report.needs.Keys)) { if ($report.needs[$k]) { $needs[$k] = $true } }
    }
    foreach ($x in $results) { if ($x.ok) { $applied++ } else { [void]$failed.Add([ordered]@{ id = [string]$x.id; error = [string]$x.error }) } }
    $themeDone = $false
    if ($wantTheme -and $null -ne $plan.theme -and [bool]$plan.theme.changed) {
        Set-VxProgress 0.92 'Setze das Farbthema …'
        $p = @{ theme = [string]$plan.theme.theme }
        if ([string]$plan.theme.theme -eq 'custom') { $p['themeColor'] = [string]$plan.theme.themeColor }
        Update-VxSettings $p
        $themeDone = $true
        Write-VxLog 'ok' ('Farbthema: ' + [string]$plan.theme.theme)
    }
    # ---- game settings: the same pipeline as the KI-Spiel-Tuner (analysis, plan through the same filter, journalled apply)
    $tunerOut = New-Object System.Collections.ArrayList
    $tunerJournals = New-Object System.Collections.ArrayList
    if ($wantTuner) {
        $n = 0
        foreach ($tp in @($plan.tuner)) {
            $n++
            $row = [ordered]@{ schemaId = [string]$tp.schemaId; name = [string]$tp.name; applied = 0; same = [int]$tp.same; error = '' }
            if (-not $tp.ok -or @($tp.changes).Count -eq 0) { [void]$tunerOut.Add($row); continue }
            Set-VxProgress (0.93 + 0.06 * $n / [math]::Max(1, @($plan.tuner).Count)) ('Stelle ' + [string]$tp.name + ' ein …')
            try {
                $an = Invoke-VxTunerAnalyzeJob ([pscustomobject]@{ key = [string]$tp.schemaId; goal = [string]$tp.goal })
                $sess = Get-VxTunerSession ([string]$an.session.id)
                $schema = Get-VxTunerGame ([string]$tp.schemaId)
                $parsed = [ordered]@{ summary = 'Aus einem importierten VELOX-Profil.'; changes = @($tp.wanted); windows = @(); tweaks = @(); manual = @(); launch = @(); sources = @() }
                $plan2 = ConvertTo-VxTunerPlan $sess $schema $parsed 'profile' 'Profil' @{} $true
                $plan2['simulated'] = [bool]$ctx.Simulate
                $sess['plan'] = $plan2; $sess['provider'] = 'profile'; $sess['status'] = 'planned'
                Add-VxTunerHistory $sess ('Plan aus dem Profil „{0}“: {1} Änderungen' -f [string]$plan.name, @($plan2.changes).Count)
                Save-VxTunerSession $sess
                $chIds = @($plan2.changes | ForEach-Object { [string]$_.id })
                if ($chIds.Count -gt 0) {
                    $ap = Invoke-VxTunerApplyJob ([pscustomobject]@{ sessionId = [string]$sess.id; changeIds = $chIds })
                    $row.applied = @($ap.applied).Count
                    if ($ap.backupId) { [void]$backups.Add([string]$ap.backupId); [void]$tunerJournals.Add([string]$ap.backupId) }
                    foreach ($f in @($ap.failed)) { [void]$failed.Add([ordered]@{ id = ([string]$tp.schemaId + ':' + [string]$f.id); error = [string]$f.error }) }
                }
            } catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $row.error = Remove-VxStackText ([string]$_.Exception.Message)
                Write-VxLog 'warn' ([string]$tp.name + ': ' + $row.error)
            }
            [void]$tunerOut.Add($row)
        }
    }
    # the game values (own journals of the KI-Spiel-Tuner) join the run, so ONE undo of the run takes the whole profile back
    if ($tunerJournals.Count -gt 0) {
        if ($runId) { Add-VxPlanRunJournals $runId @($tunerJournals) }
        else {
            $runId = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)
            try {
                Add-VxPlanRun ([ordered]@{ runId = $runId; at = (Get-VxNowIso); source = 'profile'; label = $label; journalLabel = ('Profil: ' + $label); ref = $label
                        counts = [ordered]@{ ok = 0; failed = $failed.Count; on = 0; off = 0; actions = 0; extras = 0 }
                        backupIds = @($tunerJournals | Sort-Object); journalIds = @($tunerJournals | Sort-Object); undoable = $true; undone = $false })
            } catch { $runId = '' }
        }
    }
    Set-VxProgress 1 'Fertig'
    Write-VxLog 'ok' ('Profil „{0}“: {1} Tweaks angewendet.' -f [string]$plan.name, $applied)
    return [ordered]@{ applied = $applied; failed = $failed.ToArray(); results = $results; theme = $themeDone; tuner = $tunerOut.ToArray(); backupIds = $backups.ToArray(); backupId = $(if ($backups.Count -gt 0) { [string]$backups[0] } else { $null }); needs = $needs; name = [string]$plan.name; runId = $runId; report = $report }
}

function Invoke-VxProfileApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/profile/current') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $name = [string]$Context.Request.QueryString['name']
        $p = Get-VxProfileCurrent $name
        $json = ConvertTo-VxJson $p
        Send-VxJson $Context 200 ([ordered]@{ profile = $p; code = (ConvertTo-VxShareCode $json); text = $json; summary = (Get-VxProfileSummary $p) })
        return $true
    }
    return $false
}
