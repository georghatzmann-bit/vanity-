# VELOX - core/Engine.ps1
# apply / revert / detect per action type, journal (backup) writing, restore, restore points.
# Every change is journalled BEFORE it is made (docs/ARCHITECTURE.md section 8).
# Only function definitions.

# ================================================================== journal

function New-VxJournal([string]$Kind, [string]$Label) {
    $ctx = $global:VxCtx
    $base = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + $Kind
    $id = $base
    $n = 2
    while ([IO.File]::Exists([IO.Path]::Combine($ctx.BackupDir, $id + '.json')) -or [IO.File]::Exists([IO.Path]::Combine($ctx.BackupDir, $id + '.journal'))) {
        $id = $base + '-' + $n
        $n++
    }
    $j = @{
        id = $id; label = $Label; kind = $Kind; created = (Get-VxNowIso); simulate = [bool]$ctx.Simulate
        restorePoint = $false; entries = (New-Object System.Collections.ArrayList)
        file = [IO.Path]::Combine($ctx.BackupDir, $id + '.journal'); headerWritten = $false; stream = $null
    }
    return $j
}

# Writes one JSON line into the journal's line file. The file stays open for the whole job (one
# FileStream, flushed after every entry) - opening and closing it per entry costs a virus scan
# each time on most PCs.
function Write-VxJournalLine($Journal, [string]$Line) {
    if ($null -eq $Journal.stream) {
        $Journal.stream = New-Object System.IO.FileStream($Journal.file, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
        if ($null -ne $global:VxOpenJournals) { [void]$global:VxOpenJournals.Add($Journal) }
    }
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Line + "`n")
    $Journal.stream.Write($bytes, 0, $bytes.Length)
    $Journal.stream.Flush()
}

function Close-VxJournalStream($Journal) {
    if ($null -eq $Journal -or $null -eq $Journal.stream) { return }
    try { $Journal.stream.Flush(); $Journal.stream.Dispose() } catch { $null = $_ }
    $Journal.stream = $null
    if ($null -ne $global:VxOpenJournals) { $global:VxOpenJournals.Remove($Journal) }
}

# Appends the entry to the on-disk journal (one JSON line) before the change is made.
function Add-VxJournalEntry($Journal, $Entry) {
    if ($null -eq $Journal) { return }
    if (-not $Journal.headerWritten) {
        $hdr = [ordered]@{ id = $Journal.id; label = $Journal.label; kind = $Journal.kind; created = $Journal.created; simulate = $Journal.simulate; restorePoint = $Journal.restorePoint }
        Write-VxJournalLine $Journal (ConvertTo-VxJson $hdr)
        $Journal.headerWritten = $true
    }
    Write-VxJournalLine $Journal (ConvertTo-VxJson $Entry)
    [void]$Journal.entries.Add($Entry)
}

function ConvertTo-VxJournalDoc($Journal) {
    return [ordered]@{
        id = $Journal.id; label = $Journal.label; kind = $Journal.kind; created = $Journal.created
        simulate = [bool]$Journal.simulate; restorePoint = [bool]$Journal.restorePoint
        entries = $Journal.entries.ToArray()
    }
}

# Writes <id>.json and removes the line journal. Returns the backup id, or $null when nothing changed.
function Complete-VxJournal($Journal) {
    if ($null -eq $Journal) { return $null }
    $ctx = $global:VxCtx
    Close-VxJournalStream $Journal
    if ($Journal.entries.Count -eq 0) {
        if ([IO.File]::Exists($Journal.file)) { [IO.File]::Delete($Journal.file) }
        return $null
    }
    Write-VxJsonFile -Path ([IO.Path]::Combine($ctx.BackupDir, $Journal.id + '.json')) -InputObject (ConvertTo-VxJournalDoc $Journal)
    if ([IO.File]::Exists($Journal.file)) { [IO.File]::Delete($Journal.file) }
    return $Journal.id
}

function Test-VxBackupId([string]$Id) {
    return ($Id -match '^[0-9]{8}-[0-9]{6}-[a-z]+(-[0-9]+)?$')
}

# Reads a journal (finished .json or an interrupted .journal line file).
function Read-VxBackup([string]$Id) {
    if (-not (Test-VxBackupId $Id)) { return $null }
    $dir = $global:VxCtx.BackupDir
    $json = [IO.Path]::Combine($dir, $Id + '.json')
    if ([IO.File]::Exists($json)) { return (Read-VxJsonFile $json) }
    $lines = [IO.Path]::Combine($dir, $Id + '.journal')
    if ([IO.File]::Exists($lines)) {
        # the running job may still hold the file open for writing
        $text = ''
        $fs = New-Object System.IO.FileStream($lines, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try { $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8); $text = $sr.ReadToEnd() } finally { $fs.Dispose() }
        $all = @(($text -split "\r?\n") | Where-Object { $_.Trim() })
        if ($all.Count -eq 0) { return $null }
        $hdr = ConvertFrom-VxJsonText $all[0]
        $entries = New-Object System.Collections.ArrayList
        for ($i = 1; $i -lt $all.Count; $i++) {
            try { [void]$entries.Add((ConvertFrom-VxJsonText $all[$i])) } catch { $null = $_ }
        }
        return [pscustomobject]@{
            id = $hdr.id; label = ([string]$hdr.label + ' (unterbrochen)'); kind = $hdr.kind; created = $hdr.created
            simulate = $hdr.simulate; restorePoint = $hdr.restorePoint; entries = $entries.ToArray()
        }
    }
    return $null
}

function Test-VxEntryRestorable($Entry) {
    $op = [string](Get-VxProp $Entry 'op')
    if ($op -eq 'appx' -or $op -eq 'cmd' -or $op -eq 'clean') { return $false }
    if ((Test-VxProp $Entry 'restorable') -and (Get-VxProp $Entry 'restorable') -eq $false) { return $false }
    return $true
}

# Backup ids on disk (finished .json and interrupted .journal files). Newest first by id, or with
# -Oldest in the order they were written (file time, then id - two backups of the same second can
# have ids that do not sort by time).
function Get-VxBackupIds([switch]$Oldest) {
    $dir = $global:VxCtx.BackupDir
    if (-not [IO.Directory]::Exists($dir)) { return @() }
    $ids = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) {
        $ext = $f.Extension.ToLowerInvariant()
        if ($ext -ne '.json' -and $ext -ne '.journal') { continue }
        $id = [IO.Path]::GetFileNameWithoutExtension($f.Name)
        if (-not (Test-VxBackupId $id)) { continue }
        $t = $f.LastWriteTimeUtc.Ticks
        if (-not $ids.ContainsKey($id) -or $t -gt $ids[$id]) { $ids[$id] = $t }
    }
    if ($Oldest) {
        return @($ids.Keys | Sort-Object -Property @{ Expression = { $ids[$_] } }, @{ Expression = { $_ } })
    }
    return @($ids.Keys | Sort-Object -Descending)
}

function Get-VxBackupList {
    $list = New-Object System.Collections.ArrayList
    foreach ($id in @(Get-VxBackupIds)) {
        try {
            $b = Read-VxBackup $id
            if ($null -eq $b) { continue }
            $entries = @(Get-VxProp $b 'entries' @())
            $restorable = (@($entries | Where-Object { Test-VxEntryRestorable $_ }).Count -gt 0)
            # tweakCount: distinct catalog tweak ids in the journal (count stays the number of values);
            # 'detweak', 'restore', 'game', 'startup' are not tweak ids
            $tids = @{}
            foreach ($e in $entries) {
                $tid = [string](Get-VxProp $e 'tweakId' '')
                if ($tid -match '^[a-z0-9]+(\.[a-z0-9-]+)+$') { $tids[$tid] = $true }
            }
            [void]$list.Add([ordered]@{
                    id = $id; label = [string]$b.label; kind = [string]$b.kind; created = (ConvertTo-VxIsoText $b.created)
                    count = $entries.Count; tweakCount = $tids.Count; simulate = [bool](Get-VxProp $b 'simulate' $false); restorable = $restorable
                })
        } catch { Write-VxLog 'warn' "Sicherung $id unlesbar: $($_.Exception.Message)" }
    }
    return $list.ToArray()
}

# ================================================================== journalled primitives
# Each returns $true when something was changed.

function Get-VxRegSnapshot([string]$Path, [string]$Name) {
    $v = Get-VxRegValue $Path $Name
    if (-not $v.exists) { return [ordered]@{ exists = $false; kind = $null; value = $null } }
    return [ordered]@{ exists = $true; kind = $v.kind; value = $v.value }
}

# Sets a registry value ($Value $null = delete the value).
function Set-VxRegJ($J, [string]$Path, [string]$Name, [string]$Kind, $Value, [string]$TweakId = $null) {
    $before = Get-VxRegSnapshot $Path $Name
    if ($null -eq $Value) {
        if (-not $before.exists) { return $false }
        $after = [ordered]@{ exists = $false; kind = $null; value = $null }
    } else {
        if ($before.exists -and $before.kind -eq $Kind -and (Test-VxRegEqual $Kind $before.value $Value)) { return $false }
        $after = [ordered]@{ exists = $true; kind = $Kind; value = $Value }
    }
    Add-VxJournalEntry $J ([ordered]@{ op = 'reg'; path = $Path; name = $Name; before = $before; after = $after; tweakId = $TweakId })
    if ($null -eq $Value) { Remove-VxRegValue $Path $Name } else { Set-VxRegValue $Path $Name $Kind $Value }
    return $true
}

# Creates or deletes a key. Deleting exports the whole tree into the journal first.
function Set-VxRegKeyJ($J, [string]$Path, [bool]$Present, [string]$TweakId = $null, $Tree = $null) {
    $exists = Test-VxRegKey $Path
    if ($exists -eq $Present) {
        # the key is back (e.g. re-created by a later tweak): overwrite its values journalled, so this
        # restore can itself be undone and nothing newer is lost silently
        if ($Present -and $null -ne $Tree) { Import-VxRegTree $Tree $J $TweakId }
        return $false
    }
    if ($Present) {
        Add-VxJournalEntry $J ([ordered]@{ op = 'regkey'; path = $Path; before = $false; after = $true; tree = $null; tweakId = $TweakId })
        if ($null -ne $Tree) { Import-VxRegTree $Tree } else { New-VxRegKey $Path }
    } else {
        $export = Export-VxRegTree $Path
        Add-VxJournalEntry $J ([ordered]@{ op = 'regkey'; path = $Path; before = $true; after = $false; tree = $export; tweakId = $TweakId })
        Remove-VxRegKey $Path
    }
    return $true
}

function Set-VxServiceJ($J, [string]$Name, [string]$Start, [bool]$StopNow, [bool]$StartNow, [string]$TweakId = $null) {
    $before = Get-VxServiceStart $Name
    if ($null -eq $before) { return $false }
    if ($before -eq $Start) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'service'; name = $Name; before = $before; after = $Start; tweakId = $TweakId })
    Set-VxServiceStart $Name $Start $StopNow $StartNow
    return $true
}

function Set-VxTaskJ($J, [string]$Path, [bool]$Enabled, [string]$TweakId = $null) {
    $before = Get-VxTaskState $Path
    if ($null -eq $before) { return $false }
    if ([bool]$before -eq $Enabled) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'task'; path = $Path; before = [bool]$before; after = $Enabled; tweakId = $TweakId })
    Set-VxTaskState $Path $Enabled
    return $true
}

# $Value $null = /deletevalue
function Set-VxBcdJ($J, [string]$Name, $Value, [string]$TweakId = $null) {
    $before = Get-VxBcdValue $Name
    if ($null -eq $Value) {
        if ($null -eq $before) { return $false }
    } elseif (Test-VxBcdEqual $before $Value) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'bcd'; name = $Name; before = $before; after = $Value; tweakId = $TweakId })
    if ($null -eq $Value) { Remove-VxBcdValue $Name } else { Set-VxBcdValue $Name ([string]$Value) }
    return $true
}

function Set-VxPlanJ($J, [string]$Guid, [string]$TweakId = $null) {
    $before = (Get-VxActivePlan).guid
    if ($before -eq $Guid.ToLowerInvariant()) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'powerplan'; before = $before; after = $Guid.ToLowerInvariant(); tweakId = $TweakId })
    Set-VxActivePlanGuid $Guid
    return $true
}

# Changes a power setting in one scheme ('' = the active one). The journal records the scheme GUID,
# so a restore writes the old value back into the plan it came from, whatever plan is active then.
function Set-VxPowerSettingJ($J, [string]$Subgroup, [string]$Setting, $Ac, $Dc, $Default, [string]$TweakId = $null, [string]$Scheme = '') {
    if (-not $Scheme) { $Scheme = Get-VxActiveSchemeGuid }
    $before = Get-VxPowerSetting $Subgroup $Setting $Default $Scheme
    if ($null -eq $before) { throw 'Diese Energieoption gibt es auf diesem PC nicht.' }
    $sameAc = ($null -eq $Ac -or [long]$before.ac -eq [long]$Ac)
    $sameDc = ($null -eq $Dc -or ($null -ne $before.dc -and [long]$before.dc -eq [long]$Dc))
    if ($sameAc -and $sameDc) { return $false }
    $afterDc = $Dc
    if ($null -eq $afterDc) { $afterDc = $before.dc }
    $afterAc = $Ac
    if ($null -eq $afterAc) { $afterAc = $before.ac }
    $schemeOut = $null
    if ($Scheme) { $schemeOut = $Scheme.ToLowerInvariant() }
    Add-VxJournalEntry $J ([ordered]@{
            op = 'powersetting'; subgroup = $Subgroup; setting = $Setting; scheme = $schemeOut
            before = [ordered]@{ ac = $before.ac; dc = $before.dc }; after = [ordered]@{ ac = $afterAc; dc = $afterDc }; tweakId = $TweakId
        })
    Set-VxPowerSetting $Subgroup $Setting $Ac $Dc $Scheme
    return $true
}

function Set-VxFeatureJ($J, [string]$Name, [bool]$Enabled, [string]$TweakId = $null) {
    $before = Get-VxFeatureState $Name
    if ($null -eq $before) { return $false }
    if ([bool]$before -eq $Enabled) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'feature'; name = $Name; before = [bool]$before; after = $Enabled; tweakId = $TweakId })
    Set-VxFeatureState $Name $Enabled
    return $true
}

# ================================================================== ps scripts

# Runs catalog/detweak script source. A script that changes something can touch what the provider
# cache holds (powercfg, bcdedit, features, apps), so the parts it can touch are dropped afterwards -
# later reads must see the real state again. -ReadOnly (detect scripts) keeps the cache: dropping
# the app or feature list after every status read made big jobs re-read them dozens of times.
function Invoke-VxPsSource([string]$Source, [switch]$ReadOnly) {
    $sb = [scriptblock]::Create($Source)
    try { return @(& $sb) }
    finally { if (-not $ReadOnly) { try { Clear-VxCacheFor $Source } catch { $null = $_ } } }
}

# Drops the cached reads a script may have changed (by what it calls).
function Clear-VxCacheFor([string]$Source) {
    $c = $global:VxCtx.Cache
    $drop = New-Object System.Collections.Generic.List[string]
    if ($Source -match '(?i)powercfg|PowerSetting|Win32_PowerPlan') { foreach ($k in @('activePlan', 'planTable', 'pwsDump')) { $drop.Add($k) } }
    if ($Source -match '(?i)bcdedit') { $drop.Add('bcd') }
    if ($Source -match '(?i)OptionalFeature|dism') { $drop.Add('features') }
    if ($Source -match '(?i)Appx') { $drop.Add('appx') }
    # anything else a script could do is not cached (registry, services and tasks are read live)
    foreach ($k in $drop) { $c.Remove($k) }
}

# German error when a per-user script would hit the wrong account (see Get-VxDesktopUser).
function Get-VxPerUserBlockText {
    $du = $global:VxCtx.DesktopUser
    $n = ''
    if ($null -ne $du) { $n = [string]$du.name }
    return ("VELOX läuft mit einem anderen Konto als dem angemeldeten ({0}). Diese Einstellung gilt nur für ein Benutzerkonto und würde im falschen Konto landen. Melde dich mit einem Administratorkonto an und starte VELOX dort." -f $n)
}

function Get-VxPsKey($Tweak, [int]$Index) { return ([string]$Tweak.id + '#' + $Index) }

function Invoke-VxPsAction($J, $Action, $Tweak, [int]$Index, [string]$Mode) {
    $src = [string](Get-VxProp $Action $Mode)
    if ([string]::IsNullOrWhiteSpace($src)) {
        if ($Mode -eq 'revert') { throw 'Für diesen Tweak gibt es kein Zurücksetzen.' }
        return $false
    }
    if ($null -ne $global:VxCtx.DesktopUser -and ((Test-VxPerUserScript $src) -or (Test-VxPerUserScript ([string](Get-VxProp $Action 'detect'))))) {
        throw (Get-VxPerUserBlockText)
    }
    # Scripts run blind, so ask "detect" first: an already-reached target is neither run nor
    # journalled - otherwise restoring this backup later would undo a state that existed before.
    $want = 'default'
    if ($Mode -eq 'apply') { $want = 'applied' }
    $now = 'unknown'
    try { $now = Get-VxPsState $Action $Tweak $Index } catch { $now = 'unknown' }
    if ($now -eq $want) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'ps'; tweakId = [string]$Tweak.id; index = $Index; mode = $Mode })
    $ctx = $global:VxCtx
    if ($ctx.Simulate) {
        if (-not ($ctx.Sim.ps -is [hashtable])) { $ctx.Sim.ps = @{} }
        $flag = 'default'
        if ($Mode -eq 'apply') { $flag = 'applied' }
        $ctx.Sim.ps[(Get-VxPsKey $Tweak $Index)] = $flag
        Write-VxLog 'info' ("[Testmodus] Skript von '{0}' ({1}) nur vermerkt" -f $Tweak.id, $Mode)
        return $true
    }
    $null = Invoke-VxPsSource $src
    return $true
}

function Get-VxPsState($Action, $Tweak, [int]$Index) {
    $ctx = $global:VxCtx
    if ($ctx.Simulate) {
        if (-not ($ctx.Sim.ps -is [hashtable])) { $ctx.Sim.ps = @{} }
        $k = Get-VxPsKey $Tweak $Index
        if ($ctx.Sim.ps.ContainsKey($k)) { return $ctx.Sim.ps[$k] }
        if (-not $ctx.Windows) { return 'default' }
    }
    $src = [string](Get-VxProp $Action 'detect')
    if ([string]::IsNullOrWhiteSpace($src)) { return 'unknown' }
    # it would read the elevated account's data, not the desktop user's
    if ($null -ne $ctx.DesktopUser -and (Test-VxPerUserScript $src)) { return 'unknown' }
    $out = @(Invoke-VxPsSource $src -ReadOnly)
    if ($out.Count -eq 0) { return 'unknown' }
    $last = $out[$out.Count - 1]
    if ($last -is [bool]) { if ($last) { return 'applied' } return 'default' }
    return 'unknown'
}

# ================================================================== detect

# Returns one state per target: 'applied','default','other','na','unknown'.
function Get-VxActionState($Action, $Tweak, [int]$Index = 0) {
    $type = [string](Get-VxProp $Action 'type')
    switch ($type) {
        'reg' {
            $targets = @(Resolve-VxRegPattern ([string]$Action.path))
            if ($targets.Count -eq 0) { return 'na' }
            $only = [bool](Get-VxProp $Action 'onlyExisting' $false)
            $def = Get-VxActionDefault $Action
            $kind = [string]$Action.kind
            $out = @()
            $wild = ([string]$Action.path).Contains('*')
            foreach ($t in $targets) {
                $cur = $null
                try { $cur = Get-VxRegValue $t ([string]$Action.name) }
                catch {
                    # one unreadable subkey of a '*' level (e.g. the SYSTEM-only display class key
                    # 'Properties') must not make the whole tweak unknown
                    if ($wild -and (Test-VxAccessDenied $_)) { $out += 'na'; continue }
                    throw
                }
                if (-not $cur.exists) {
                    if ($only) { $out += 'na' } else { $out += 'default' }
                    continue
                }
                if (Test-VxRegEqual $kind $cur.value $Action.value) { $out += 'applied' }
                elseif ($null -ne $def -and (Test-VxRegEqual $kind $cur.value $def)) { $out += 'default' }
                else { $out += 'other' }
            }
            return $out
        }
        'regkey' {
            $present = [bool]$Action.present
            $targets = @(Resolve-VxRegPattern ([string]$Action.path))
            if ($targets.Count -eq 0) { if ($present) { return 'default' } return 'applied' }
            $out = @()
            foreach ($t in $targets) {
                if ((Test-VxRegKey $t) -eq $present) { $out += 'applied' } else { $out += 'default' }
            }
            return $out
        }
        'service' {
            $cur = Get-VxServiceStart ([string]$Action.name)
            if ($null -eq $cur) { return 'na' }
            if ($cur -eq [string]$Action.start) { return 'applied' }
            if ($cur -eq [string](Get-VxActionDefault $Action)) { return 'default' }
            return 'other'
        }
        'task' {
            $cur = Get-VxTaskState ([string]$Action.path)
            if ($null -eq $cur) { return 'na' }
            if ([bool]$cur -eq [bool]$Action.enabled) { return 'applied' }
            return 'default'
        }
        'bcd' {
            $cur = Get-VxBcdValue ([string]$Action.name)
            $def = Get-VxProp $Action 'default'
            if ($null -ne $cur -and (Test-VxBcdEqual $cur $Action.value)) { return 'applied' }
            if ($null -eq $cur -and $null -eq $def) { return 'default' }
            if ($null -ne $cur -and $null -ne $def -and (Test-VxBcdEqual $cur $def)) { return 'default' }
            if ($null -eq $cur) { return 'default' }
            return 'other'
        }
        'powerplan' {
            $active = (Get-VxActivePlan).guid
            if ((Get-VxPlanCandidates ([string]$Action.plan)) -contains $active) { return 'applied' }
            $def = [string](Get-VxProp $Action 'default' 'balanced')
            if ((Get-VxPlanCandidates $def) -contains $active) { return 'default' }
            return 'other'
        }
        'powersetting' {
            $def = Get-VxProp $Action 'default'
            $cur = Get-VxPowerSetting ([string]$Action.subgroup) ([string]$Action.setting) $def
            if ($null -eq $cur) { return 'na' }
            $ac = Get-VxProp $Action 'ac'
            $dc = Get-VxProp $Action 'dc'
            $okAc = ($null -eq $ac -or [long]$cur.ac -eq [long]$ac)
            $okDc = ($null -eq $dc -or ($null -ne $cur.dc -and [long]$cur.dc -eq [long]$dc))
            if ($okAc -and $okDc) { return 'applied' }
            if ($null -ne $def) {
                $dac = Get-VxProp $def 'ac'
                $ddc = Get-VxProp $def 'dc'
                $dOkAc = ($null -eq $dac -or [long]$cur.ac -eq [long]$dac)
                $dOkDc = ($null -eq $ddc -or $null -eq $dc -or ($null -ne $cur.dc -and [long]$cur.dc -eq [long]$ddc))
                if ($dOkAc -and $dOkDc) { return 'default' }
            }
            return 'other'
        }
        'feature' {
            $cur = Get-VxFeatureState ([string]$Action.name)
            if ($null -eq $cur) { return 'na' }
            if ([bool]$cur -eq [bool]$Action.enabled) { return 'applied' }
            return 'default'
        }
        'appx' {
            $inst = Test-VxAppxInstalled ([string]$Action.package)
            if ($null -eq $inst) { return 'unknown' }
            if ($inst) { return 'default' }
            return 'applied'
        }
        'ps' { return (Get-VxPsState $Action $Tweak $Index) }
        'clean' { return 'na' }
    }
    return 'unknown'
}

# ================================================================== apply / revert one action

# Returns the number of changes made. Throws (German message) on failure.
function Invoke-VxAction($J, $Action, $Tweak, [int]$Index, [string]$Mode) {
    $type = [string](Get-VxProp $Action 'type')
    $tid = [string]$Tweak.id
    $apply = ($Mode -eq 'apply')
    $changed = 0
    switch ($type) {
        'reg' {
            $only = [bool](Get-VxProp $Action 'onlyExisting' $false)
            $kind = [string]$Action.kind
            $name = [string]$Action.name
            $target = $Action.value
            if (-not $apply) { $target = Get-VxActionDefault $Action }
            $wild = ([string]$Action.path).Contains('*')
            foreach ($t in @(Resolve-VxRegPattern ([string]$Action.path))) {
                try {
                    if ($only -and -not (Get-VxRegValue $t $name).exists) { continue }
                    if (Set-VxRegJ $J $t $name $kind $target $tid) { $changed++ }
                } catch {
                    if ($wild -and (Test-VxAccessDenied $_)) {
                        Write-VxLog 'info' ("{0}: übersprungen, nur für Windows selbst lesbar" -f $t)
                        continue
                    }
                    throw (Get-VxErrorText $_ ("Registry {0}\{1}" -f $t, $name))
                }
            }
        }
        'regkey' {
            $want = [bool]$Action.present
            if (-not $apply) { $want = [bool]$Action.default }
            foreach ($t in @(Resolve-VxRegPattern ([string]$Action.path))) {
                try {
                    if (Set-VxRegKeyJ $J $t $want $tid) { $changed++ }
                } catch { throw (Get-VxErrorText $_ ("Registry-Schlüssel {0}" -f $t)) }
            }
        }
        'service' {
            $name = [string]$Action.name
            if ($apply) {
                $start = [string]$Action.start
                $stop = ($start -eq 'Disabled' -and (Get-VxProp $Action 'stop' $true) -ne $false)
                if (Set-VxServiceJ $J $name $start $stop $false $tid) { $changed++ }
            } else {
                $def = [string](Get-VxActionDefault $Action)
                $startNow = ($def -eq 'Automatic' -or $def -eq 'AutomaticDelayed')
                if (Set-VxServiceJ $J $name $def $false $startNow $tid) { $changed++ }
            }
        }
        'task' {
            $en = [bool]$Action.enabled
            if (-not $apply) { $en = [bool]$Action.default }
            if (Set-VxTaskJ $J ([string]$Action.path) $en $tid) { $changed++ }
        }
        'bcd' {
            $v = $Action.value
            if (-not $apply) { $v = Get-VxProp $Action 'default' }
            if (Set-VxBcdJ $J ([string]$Action.name) $v $tid) { $changed++ }
        }
        'powerplan' {
            $plan = [string]$Action.plan
            if (-not $apply) { $plan = [string](Get-VxProp $Action 'default' 'balanced') }
            $guid = Resolve-VxPlanGuid $plan
            if (Set-VxPlanJ $J $guid $tid) { $changed++ }
        }
        'powersetting' {
            $sub = [string]$Action.subgroup
            $set = [string]$Action.setting
            $def = Get-VxProp $Action 'default'
            $wantAc = Get-VxProp $Action 'ac'
            $wantDc = Get-VxProp $Action 'dc'
            # the value lives in the active plan - remember it per plan
            $scheme = Get-VxActiveSchemeGuid
            $legacyKey = ($sub + '|' + $set).ToLowerInvariant()
            $key = ($scheme + '|' + $legacyKey).ToLowerInvariant()
            $st = $global:VxCtx.State
            if ($apply) {
                $cur = Get-VxPowerSetting $sub $set $def $scheme
                if ($null -ne $cur -and -not $st.powersettingBefore.ContainsKey($key)) {
                    # already applied only when every half the tweak sets matches; otherwise keep the
                    # complete previous state (also a custom DC value the tweak does not change)
                    $okAc = ($null -eq $wantAc -or ($null -ne $cur.ac -and [long]$cur.ac -eq [long]$wantAc))
                    $okDc = ($null -eq $wantDc -or ($null -ne $cur.dc -and [long]$cur.dc -eq [long]$wantDc))
                    if (-not ($okAc -and $okDc)) { $st.powersettingBefore[$key] = @{ ac = $cur.ac; dc = $cur.dc } }
                }
                if (Set-VxPowerSettingJ $J $sub $set $wantAc $wantDc $def $tid $scheme) { $changed++ }
            } else {
                # only the halves the tweak changes are written back - an AC-only tweak never touches DC
                $ac = $null; $dc = $null
                if ($null -ne $wantAc) { $ac = Get-VxProp $def 'ac' }
                if ($null -ne $wantDc) { $dc = Get-VxProp $def 'dc' }
                $prev = $null
                if ($st.powersettingBefore.ContainsKey($key)) { $prev = $st.powersettingBefore[$key] }
                elseif ($st.powersettingBefore.ContainsKey($legacyKey)) { $prev = $st.powersettingBefore[$legacyKey] }
                if ($null -ne $prev) {
                    if ($null -ne $wantAc -and $null -ne (Get-VxProp $prev 'ac')) { $ac = Get-VxProp $prev 'ac' }
                    if ($null -ne $wantDc -and $null -ne (Get-VxProp $prev 'dc')) { $dc = Get-VxProp $prev 'dc' }
                }
                if (Set-VxPowerSettingJ $J $sub $set $ac $dc $def $tid $scheme) { $changed++ }
                $st.powersettingBefore.Remove($key)
                $st.powersettingBefore.Remove($legacyKey)
            }
        }
        'feature' {
            $en = [bool]$Action.enabled
            if (-not $apply) { $en = [bool]$Action.default }
            if (Set-VxFeatureJ $J ([string]$Action.name) $en $tid) { $changed++ }
        }
        'appx' {
            if (-not $apply) { throw 'Entfernte Apps können nur über den Microsoft Store wieder installiert werden.' }
            $pkg = [string]$Action.package
            $inst = Test-VxAppxInstalled $pkg
            if ($inst -ne $false) {
                Add-VxJournalEntry $J ([ordered]@{ op = 'appx'; package = $pkg; restorable = $false; tweakId = $tid })
                Remove-VxAppxPackage $pkg
                $changed++
            }
        }
        'ps' {
            if (Invoke-VxPsAction $J $Action $Tweak $Index $Mode) { $changed++ }
        }
        'clean' { throw 'Reinigungsaktionen werden über "Ausführen" gestartet.' }
        default { throw "Unbekannter Aktionstyp '$type'" }
    }
    return $changed
}

# ================================================================== one tweak

# Applies or reverts one tweak. Returns [ordered]@{ id; ok; status; error; changed }.
function Invoke-VxTweakChange($Tweak, [string]$Mode, $J) {
    $id = [string]$Tweak.id
    $res = [ordered]@{ id = $id; ok = $true; status = $null; error = $null; changed = 0 }
    $kind = Get-VxTweakKind $Tweak
    if ($kind -eq 'action') {
        if ($Mode -ne 'apply') { $res.ok = $false; $res.error = 'Einmal-Aktionen kann man nicht rückgängig machen.'; return $res }
        $r = Invoke-VxRunAction $Tweak $J
        $res.ok = [bool]$r.ok
        if (-not $r.ok) { $res.error = $r.message }
        $res.changed = 1
        return $res
    }
    if ($kind -eq 'remove' -and $Mode -ne 'apply') {
        $res.ok = $false
        $res.error = 'Entfernte Apps können nur über den Microsoft Store wieder installiert werden.'
        $st = Get-VxTweakStatus $Tweak
        if ($null -ne $st) { $res.status = $st.status }
        return $res
    }
    if ($Mode -eq 'apply') {
        $w = Test-VxWhen $Tweak $global:VxCtx.State.profile $true
        if (-not $w.ok) { $res.ok = $false; $res.status = 'na'; $res.error = $w.reason; return $res }
    }
    $actions = @($Tweak.actions)
    $order = @(0..($actions.Count - 1))
    if ($Mode -ne 'apply') { [Array]::Reverse($order) }
    $errors = @()
    if ($actions.Count -gt 0) {
        foreach ($i in $order) {
            try { $res.changed += (Invoke-VxAction $J $actions[$i] $Tweak $i $Mode) }
            catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $errors += (Get-VxErrorText $_)
            }
        }
    }
    if ($errors.Count -gt 0) { $res.ok = $false; $res.error = ($errors -join ' | ') }
    try {
        $st = Get-VxTweakStatus $Tweak
        if ($null -ne $st) { $res.status = $st.status }
    } catch { $res.status = 'unknown' }
    return $res
}

# ================================================================== restore points
# Policy (settings.restorePoints, docs/ARCHITECTURE.md section 8):
#   first   - exactly ONE baseline restore point before the first change VELOX ever makes on this
#             PC (recorded in state.restorePointBaseline, never again after that)
#   presets - the baseline + one before presets / Detweak / KI-plan jobs with 10+ tweaks, at most
#             one per 24 h
#   off     - none
# Single toggles, revert, restore, cleanup, autostart and game boost never add one: the JSON
# journals already make them undoable. Creation runs in its own powershell.exe with a hard timeout
# and an "Überspringen" button - it can never hang a job.

function Get-VxRestorePointTimeoutSec {
    $t = [int](Get-VxProp $global:VxCtx 'RestorePointTimeoutSec' 0)
    if ($t -le 0) { $t = 90 }
    return $t
}

function Get-VxRestorePointStep { return 'Wiederherstellungspunkt wird erstellt – das kann bis zu 1–2 Minuten dauern' }

# $true when the baseline question is answered for good: created, adopted, skipped by the user, or
# three failed attempts (System Restore is broken or switched off by policy on this PC).
function Test-VxBaselineSettled {
    $b = Get-VxProp $global:VxCtx.State 'restorePointBaseline'
    if ($null -eq $b) { return $false }
    $st = [string](Get-VxProp $b 'status' '')
    if (@('created', 'adopted', 'skipped') -contains $st) { return $true }
    return ([int](Get-VxProp $b 'attempts' 0) -ge 3)
}

# ------------------------------------------------------------------ simulated restore points

# Testmodus: a fake restore point list in the overlay (seeded with a few old VELOX points, like a
# PC that ran an older VELOX version, and one from Windows itself).
function Get-VxSimRestorePoints {
    $sim = $global:VxCtx.Sim
    if (-not ($sim.rp -is [hashtable])) {
        $now = Get-Date
        $items = New-Object System.Collections.ArrayList
        $seed = @(
            @(12, 'Windows Update'), @(9, 'VELOX: Preset: Sicherer Boost'), @(8, 'VELOX: Tweaks: 3 aktiviert'), @(6, 'VELOX: Detweak'),
            @(5, 'VELOX: Tweaks: 1 aktiviert'), @(3, 'VELOX: Preset: Gaming Max'), @(2, 'VELOX: Wiederherstellung 20261003-101500-apply'))
        $n = 40
        foreach ($x in $seed) {
            $n++
            [void]$items.Add(@{ sequence = $n; description = [string]$x[1]; created = (ConvertTo-VxIsoText $now.AddDays(-[int]$x[0])); type = 12 })
        }
        $sim.rp = @{ next = $n + 1; items = $items.ToArray() }
    }
    return @($sim.rp.items)
}

function Add-VxSimRestorePoint([string]$Description) {
    $null = Get-VxSimRestorePoints
    $rp = $global:VxCtx.Sim.rp
    $seq = [long]$rp.next
    $rp.next = $seq + 1
    $item = @{ sequence = $seq; description = $Description; created = (Get-VxNowIso); type = 12 }
    $rp.items = @(@($rp.items) + @($item))
    return $item
}

# ------------------------------------------------------------------ real restore points (isolated scripts)

# Shared helpers of the isolated scripts: restore point list as hashtables, DMTF time -> ISO.
function Get-VxRestorePointScriptHead {
    return @'
if ($PSVersionTable.PSVersion.Major -lt 6) { try { Remove-TypeData -TypeName System.Array -ErrorAction Stop } catch { $null = $_ } }
function ConvertTo-RpIso([string]$s) {
    try { Add-Type -AssemblyName System.Management -ErrorAction Stop; return ([Management.ManagementDateTimeConverter]::ToDateTime($s)).ToString('yyyy-MM-ddTHH:mm:ss') }
    catch { if ($s -match '^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})') { return ('{0}-{1}-{2}T{3}:{4}:{5}' -f $Matches[1], $Matches[2], $Matches[3], $Matches[4], $Matches[5], $Matches[6]) }; return $s }
}
function Get-RpList {
    $out = @()
    foreach ($r in @(Get-CimInstance -Namespace 'root/default' -ClassName 'SystemRestore' -OperationTimeoutSec 60 -ErrorAction Stop)) {
        $out += [ordered]@{ sequence = [long]$r.SequenceNumber; description = [string]$r.Description; created = (ConvertTo-RpIso ([string]$r.CreationTime)); type = [int]$r.RestorePointType }
    }
    return $out
}
'@
}

# Isolated script: adopt the oldest existing VELOX point as baseline ($Adopt) or create a new one.
# System Restore switched off for the system drive (HRESULT 0x80070422 / code 1058) is reported as
# result.disabled; only $Enable (the user asked for a point by hand) switches it on - an automatic
# point never changes the computer protection settings behind the user's back.
function Get-VxRestorePointCreateScript([string]$Description, [bool]$Adopt, [bool]$Enable = $false) {
    $d = $Description.Replace("'", "''")
    $a = '$false'
    if ($Adopt) { $a = '$true' }
    $e = '$false'
    if ($Enable) { $e = '$true' }
    return (Get-VxRestorePointScriptHead) + @"
`$desc = '$d'
`$adopt = $a
`$enable = $e
"@ + @'

$res = [ordered]@{ ok = $false; adopted = $false; sequence = $null; created = $null; description = $desc; message = ''; throttled = $false; disabled = $false; enabled = $false }
function Test-RpDisabled([string]$Text) { return ($Text -match '(?i)0x80070422|\b1058\b') }
function New-RpPoint {
    $msg = ''
    try { Checkpoint-Computer -Description $desc -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop -WarningAction SilentlyContinue; return @{ done = $true; message = '' } } catch { $msg = [string]$_.Exception.Message }
    try {
        $r = Invoke-CimMethod -Namespace 'root/default' -ClassName 'SystemRestore' -MethodName 'CreateRestorePoint' -Arguments @{ Description = $desc; RestorePointType = [uint32]12; EventType = [uint32]100 } -OperationTimeoutSec 120 -ErrorAction Stop
        if ([int]$r.ReturnValue -eq 0) { return @{ done = $true; message = '' } }
        if (-not $msg) { $msg = 'SystemRestore-Fehlercode ' + $r.ReturnValue }
        elseif (([int]$r.ReturnValue) -eq 1058) { $msg += ' (1058)' }
    } catch { if (-not $msg) { $msg = [string]$_.Exception.Message } }
    return @{ done = $false; message = $msg }
}
$list = @()
try { $list = @(Get-RpList) } catch { $res.message = 'Liste nicht lesbar: ' + $_.Exception.Message }
$own = @($list | Where-Object { [string]$_.description -like 'VELOX*' } | Sort-Object { [long]$_.sequence })
if ($adopt -and $own.Count -gt 0) {
    $res.ok = $true; $res.adopted = $true; $res.sequence = [long]$own[0].sequence; $res.created = $own[0].created; $res.description = $own[0].description
} else {
    $maxSeq = 0
    foreach ($r in $list) { if ([long]$r.sequence -gt $maxSeq) { $maxSeq = [long]$r.sequence } }
    $try = New-RpPoint
    if (-not $try.done -and (Test-RpDisabled $try.message) -and $enable) {
        try { Enable-ComputerRestore -Drive ($env:SystemDrive + '\') -ErrorAction Stop; $res.enabled = $true; $try = New-RpPoint }
        catch { $try.message = 'Computerschutz: ' + $_.Exception.Message }
    }
    $done = [bool]$try.done
    if (-not $done) {
        $res.message = [string]$try.message
        if (Test-RpDisabled $res.message) { $res.disabled = $true }
    }
    $new = @()
    try { $new = @(Get-RpList | Where-Object { [long]$_.sequence -gt $maxSeq -and [string]$_.description -eq $desc } | Sort-Object { [long]$_.sequence }) } catch { $null = $_ }
    if ($new.Count -gt 0) { $res.ok = $true; $res.sequence = [long]$new[-1].sequence; $res.created = $new[-1].created; $res.message = ''; $res.disabled = $false }
    elseif ($done) { $res.throttled = $true; $res.message = 'Windows hat keinen neuen Punkt angelegt (höchstens einer pro 24 Stunden).' }
}
[Console]::Out.WriteLine('VXRESULT ' + (ConvertTo-Json -InputObject $res -Compress -Depth 5))
'@
}

function Get-VxRestorePointListScript {
    return (Get-VxRestorePointScriptHead) + @'

$res = [ordered]@{ ok = $true; items = @(); message = '' }
try { $res.items = @(Get-RpList) } catch { $res.ok = $false; $res.message = [string]$_.Exception.Message }
[Console]::Out.WriteLine('VXRESULT ' + (ConvertTo-Json -InputObject $res -Compress -Depth 5))
'@
}

# Isolated script: deletes restore points one by one (SRRemoveRestorePoint, srclient.dll) and prints
# "VXRM <sequence> <code>" after each one, so a timeout still tells which ones are gone.
function Get-VxRestorePointRemoveScript([long[]]$Sequences) {
    $list = (@($Sequences) | ForEach-Object { [string][long]$_ }) -join ','
    return @"
`$seqs = @($list)
"@ + @'

Add-Type -Namespace VxSr -Name Native -MemberDefinition '[DllImport("srclient.dll")] public static extern int SRRemoveRestorePoint(int index);' -ErrorAction Stop
foreach ($s in $seqs) {
    $rc = -1
    try { $rc = [VxSr.Native]::SRRemoveRestorePoint([int]$s) } catch { $rc = -1 }
    [Console]::Out.WriteLine(('VXRM {0} {1}' -f [long]$s, [int]$rc))
    [Console]::Out.Flush()
}
'@
}

# Codes of a remove run: @{ '<sequence>' = <code> } from its "VXRM" lines.
function Get-VxRestorePointRemoveCodes([string]$Output) {
    $codes = @{}
    foreach ($line in ([string]$Output -split "\r?\n")) {
        $m = [regex]::Match($line, '^VXRM (\d+) (-?\d+)\s*$')
        if ($m.Success) { $codes[$m.Groups[1].Value] = [int]$m.Groups[2].Value }
    }
    return $codes
}

# Restore points on this PC: @{ ok; items = @( @{ sequence; description; created; velox; manual } ); message }.
# manual = a point the user made on purpose ("Wiederherstellungspunkt erstellen") - never cleaned up.
function Get-VxRestorePoints {
    $ctx = $global:VxCtx
    $items = @()
    $ok = $true
    $msg = ''
    if ($ctx.Simulate) {
        $items = @(Get-VxSimRestorePoints)
    } else {
        $x = Invoke-VxIsolated -Script (Get-VxRestorePointListScript) -TimeoutSec 60 -Skippable -Step 'Lese Wiederherstellungspunkte'
        $r = Get-VxIsolatedResult $x.output
        if ($null -eq $r) {
            $ok = $false
            $msg = 'Die Wiederherstellungspunkte konnten nicht gelesen werden.'
            if ($x.timedOut) { $msg = 'Windows hat nach 60 s noch keine Liste geliefert.' }
            elseif ($x.skipped) { $msg = 'Übersprungen.' }
            elseif ($x.error) { $msg += ' (' + $x.error + ')' }
        } else {
            $ok = [bool]$r.ok
            $msg = [string](Get-VxProp $r 'message' '')
            $items = @(Get-VxProp $r 'items' @())
        }
    }
    $out = New-Object System.Collections.ArrayList
    foreach ($i in @($items | Sort-Object { [long](Get-VxProp $_ 'sequence' 0) })) {
        $d = [string](Get-VxProp $i 'description' '')
        [void]$out.Add([ordered]@{
                sequence = [long](Get-VxProp $i 'sequence' 0); description = $d; created = (ConvertTo-VxIsoText (Get-VxProp $i 'created'))
                velox = ($d -match '^\s*VELOX'); manual = (Test-VxManualRestorePoint $d)
            })
    }
    return @{ ok = $ok; items = $out.ToArray(); message = $msg }
}

# "VELOX: Manuell" (and "VELOX: VELOX manuell" of older versions).
function Test-VxManualRestorePoint([string]$Description) {
    return ($Description -match '(?i)^\s*VELOX:\s*(VELOX\s+)?manuell')
}

# Points the clean-up deletes: VELOX points except the one that stays and the manual ones.
function Get-VxExtraRestorePoints($Items, $Keep) {
    return @(@($Items) | Where-Object { $_.velox -and -not $_.manual -and ($null -eq $Keep -or [long]$_.sequence -ne [long]$Keep.sequence) })
}

# Records the outcome of a baseline attempt in the (mode-specific) state and saves it at once.
function Set-VxBaselineRecord([string]$Status, $Info) {
    $st = $global:VxCtx.State
    $prev = Get-VxProp $st 'restorePointBaseline'
    $attempts = [int](Get-VxProp $prev 'attempts' 0) + 1
    $st.restorePointBaseline = @{
        status = $Status; created = (Get-VxProp $Info 'created' (Get-VxNowIso)); sequence = (Get-VxProp $Info 'sequence')
        description = [string](Get-VxProp $Info 'description' ''); attempts = $attempts; tried = (Get-VxNowIso)
    }
    Save-VxState
}

# Creates (or for the baseline: adopts) a restore point. $Kind: baseline | extra | manual.
# Returns @{ ok; created; adopted; skipped; timedOut; message }. Never throws except on cancel.
function New-VxRestorePoint([string]$Label, [string]$Kind = 'manual') {
    $ctx = $global:VxCtx
    $isBaseline = ($Kind -eq 'baseline')
    # the first restore point VELOX makes is the baseline, whatever started it
    if (-not $isBaseline -and -not (Test-VxBaselineSettled)) { $isBaseline = $true }
    $desc = 'VELOX: ' + $Label
    if ($desc.Length -gt 200) { $desc = $desc.Substring(0, 200) }
    $step = Get-VxRestorePointStep
    Set-VxProgress -Step $step
    $out = @{ ok = $false; created = $false; adopted = $false; skipped = $false; timedOut = $false; disabled = $false; message = ''; sequence = $null; createdAt = $null }
    $r = $null
    if ($ctx.Simulate -and -not (Get-VxProp $ctx 'SimRestorePointScript')) {
        $own = @(Get-VxSimRestorePoints | Where-Object { [string]$_.description -like 'VELOX*' } | Sort-Object { [long]$_.sequence })
        if ($isBaseline -and $own.Count -gt 0) {
            $r = @{ ok = $true; adopted = $true; sequence = $own[0].sequence; created = $own[0].created; description = $own[0].description }
        } else {
            $item = Add-VxSimRestorePoint $desc
            $r = @{ ok = $true; adopted = $false; sequence = $item.sequence; created = $item.created; description = $desc }
        }
        Write-VxLog 'info' ("[Testmodus] Wiederherstellungspunkt '{0}' wurde nur simuliert." -f $desc)
        Save-VxSim
    } else {
        $script = Get-VxRestorePointCreateScript $desc $isBaseline ($Kind -eq 'manual')
        # tests replace the script (e.g. one that hangs) to exercise timeout and skip
        if ($ctx.Simulate) { $script = [string]$ctx.SimRestorePointScript }
        $srKey = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
        $prev = $null
        $touchFreq = (($isBaseline -or $Kind -eq 'manual') -and -not $ctx.Simulate)
        if ($touchFreq) {
            # only for the baseline and a point the user asked for: lift Windows' "one per 24 h" limit for this one point
            try { $prev = Get-VxRealRegValue $srKey 'SystemRestorePointCreationFrequency' } catch { $prev = $null }
            try { Set-VxRealRegValue $srKey 'SystemRestorePointCreationFrequency' 'DWord' 0 } catch { Write-VxLog 'warn' ('Häufigkeits-Sperre konnte nicht aufgehoben werden: ' + $_.Exception.Message) }
        }
        $x = $null
        try { $x = Invoke-VxIsolated -Script $script -TimeoutSec (Get-VxRestorePointTimeoutSec) -Skippable -Step $step }
        finally {
            if ($touchFreq) {
                try {
                    if ($null -ne $prev -and $prev.exists) { Set-VxRealRegValue $srKey 'SystemRestorePointCreationFrequency' 'DWord' $prev.value }
                    else { Remove-VxRealRegValue $srKey 'SystemRestorePointCreationFrequency' }
                } catch { $null = $_ }
            }
        }
        $out.skipped = [bool]$x.skipped
        $out.timedOut = [bool]$x.timedOut
        if (-not ($x.skipped -or $x.timedOut)) {
            $r = Get-VxIsolatedResult $x.output
            if ($null -eq $r) { $r = @{ ok = $false; message = ([string]$x.error).Trim() } }
        }
        Write-VxFileLog 'info' ("Wiederherstellungspunkt ({0}): {1} ms, Code {2}, übersprungen {3}, Zeitlimit {4}" -f $Kind, $x.ms, $x.exitCode, $x.skipped, $x.timedOut)
    }
    if ($null -ne $r -and [bool](Get-VxProp $r 'enabled' $false)) { Write-VxLog 'info' ('Der Computerschutz (Systemwiederherstellung) für Laufwerk ' + (Get-VxSystemDriveLabel) + ' wurde eingeschaltet.') }
    if ($null -ne $r -and [bool](Get-VxProp $r 'ok' $false)) {
        $out.ok = $true
        $out.adopted = [bool](Get-VxProp $r 'adopted' $false)
        $out.created = -not $out.adopted
        $out.sequence = Get-VxProp $r 'sequence'
        $out.createdAt = ConvertTo-VxIsoText (Get-VxProp $r 'created' (Get-VxNowIso))
        if ($out.created) {
            $ctx.State.restorePoints = [int](Get-VxProp $ctx.State 'restorePoints' 0) + 1
            $ctx.State.restorePointLast = Get-VxNowIso
        }
        if ($isBaseline) {
            $status = 'created'
            if ($out.adopted) { $status = 'adopted' }
            Set-VxBaselineRecord $status @{ created = $out.createdAt; sequence = $out.sequence; description = [string](Get-VxProp $r 'description' $desc) }
        } else { Save-VxState }
        if ($out.adopted) {
            $out.message = ('Dein erster VELOX-Wiederherstellungspunkt vom {0} gilt als Ausgangspunkt – es wird kein neuer angelegt.' -f (Format-VxIsoDate $out.createdAt))
            Write-VxLog 'ok' $out.message
        } else {
            $out.message = 'Wiederherstellungspunkt erstellt.'
            Write-VxLog 'ok' ("Wiederherstellungspunkt '{0}' erstellt." -f $desc)
        }
        return $out
    }
    if ($out.skipped) {
        $out.message = 'Wiederherstellungspunkt übersprungen. VELOX sichert trotzdem jeden Wert im eigenen Journal.'
        if ($isBaseline) { Set-VxBaselineRecord 'skipped' @{ description = $desc } }
    } elseif ($out.timedOut) {
        $out.message = ('Der Wiederherstellungspunkt hat länger als {0} s gedauert und wurde abgebrochen. Windows legt ihn eventuell im Hintergrund noch an. VELOX macht weiter und sichert alles im eigenen Journal.' -f (Get-VxRestorePointTimeoutSec))
        if ($isBaseline) { Set-VxBaselineRecord 'timeout' @{ description = $desc } }
    } elseif ($null -ne $r -and [bool](Get-VxProp $r 'disabled' $false)) {
        $out.disabled = $true
        $out.message = ('Der Computerschutz (Systemwiederherstellung) ist für Laufwerk {0} ausgeschaltet – Windows kann deshalb keinen Wiederherstellungspunkt anlegen. VELOX macht trotzdem weiter und sichert alles im eigenen Journal. Einschalten kannst du ihn in der Windows-Suche unter „Wiederherstellungspunkt erstellen“ → „Konfigurieren“.' -f (Get-VxSystemDriveLabel))
        if ($isBaseline) { Set-VxBaselineRecord 'failed' @{ description = $desc } }   # the UI knows created|adopted|skipped|timeout|failed
    } else {
        $why = ''
        if ($null -ne $r) { $why = [string](Get-VxProp $r 'message' '') }
        $out.message = 'Wiederherstellungspunkt konnte nicht erstellt werden. VELOX macht trotzdem weiter und sichert alles im eigenen Journal.'
        if ($why) { $out.message += ' (' + $why + ')' }
        if ($isBaseline) { Set-VxBaselineRecord 'failed' @{ description = $desc } }
    }
    Write-VxLog 'warn' $out.message
    return $out
}

# "C:" - the drive Windows runs from (System Restore is about this one).
function Get-VxSystemDriveLabel {
    $d = [string][Environment]::GetEnvironmentVariable('SystemDrive')
    if (-not $d) { $d = 'C:' }
    return $d
}

function Format-VxIsoDate([string]$Iso) {
    $d = [datetime]::MinValue
    if ([datetime]::TryParse($Iso, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) {
        return $d.ToString('dd.MM.yyyy', [Globalization.CultureInfo]::InvariantCulture)
    }
    return $Iso
}

# Called before every job that changes the system. Never fatal, never longer than the timeout.
# $Purpose: preset | plan | detweak (big jobs that may get an extra point in mode 'presets'),
# anything else = small job. $Count = number of tweaks / values the job changes.
# $Force is kept for older callers and ignored: no job forces an extra restore point any more.
function Invoke-VxAutoRestorePoint([string]$Label, $J = $null, [bool]$Force = $false, [string]$Purpose = '', [int]$Count = 0) {
    $ctx = $global:VxCtx
    $mode = Get-VxRestorePointMode
    if ($mode -eq 'off') { return }
    try {
        if (-not (Test-VxBaselineSettled)) {
            # one attempt per session: a broken System Restore costs at most one wait per start
            if ($ctx.RestorePointTried) { return }
            $ctx.RestorePointTried = $true
            $r = New-VxRestorePoint 'Ausgangszustand vor der ersten Änderung' 'baseline'
            $ctx.RestorePointDone = [bool]$r.ok
            if ($null -ne $J) { $J.restorePoint = [bool]$r.ok }
            return
        }
        if ($mode -ne 'presets') { return }
        if (@('preset', 'plan', 'detweak') -notcontains $Purpose -or $Count -lt 10) { return }
        $last = [string](Get-VxProp $ctx.State 'restorePointLast' '')
        $base = Get-VxProp $ctx.State 'restorePointBaseline'
        if (-not $last -and $null -ne $base) { $last = [string](Get-VxProp $base 'created' '') }
        $d = [datetime]::MinValue
        if ($last -and [datetime]::TryParse($last, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) -and ((Get-Date) - $d).TotalHours -lt 24) {
            Write-VxLog 'info' 'Der letzte Wiederherstellungspunkt ist jünger als 24 Stunden – VELOX legt keinen weiteren an.'
            return
        }
        $r2 = New-VxRestorePoint $Label 'extra'
        $ctx.RestorePointDone = [bool]$r2.ok
        if ($null -ne $J) { $J.restorePoint = [bool]$r2.ok }
    } catch {
        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
        Write-VxLog 'warn' ('Wiederherstellungspunkt fehlgeschlagen: ' + $_.Exception.Message)
    }
}

# Job 'restorepoint': the user asked for one (palette, Sicherungen page).
function Invoke-VxManualRestorePointJob($Params) {
    $label = [string](Get-VxProp $Params 'label' 'Manuell')
    if (-not $label) { $label = 'Manuell' }
    Set-VxProgress 0.1 (Get-VxRestorePointStep)
    $x = New-VxRestorePoint $label 'manual'
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ ok = [bool]$x.ok; message = [string]$x.message; skipped = [bool]$x.skipped; timedOut = [bool]$x.timedOut; disabled = [bool]$x.disabled; baseline = (Get-VxBaselineDto) }
}

# Which VELOX restore point stays when the others are cleaned up: the recorded baseline when it
# still exists, otherwise the oldest VELOX point.
function Get-VxRestorePointKeep($Items) {
    $own = @(@($Items) | Where-Object { $_.velox } | Sort-Object { [long]$_.sequence })
    if ($own.Count -eq 0) { return $null }
    $b = Get-VxProp $global:VxCtx.State 'restorePointBaseline'
    $seq = Get-VxProp $b 'sequence'
    if ($null -ne $seq) {
        $hit = @($own | Where-Object { [long]$_.sequence -eq [long]$seq })
        if ($hit.Count -gt 0) { return $hit[0] }
    }
    return $own[0]
}

# Job 'restorepoint-list': { ok, items, keep, extra, baseline, mode, message }.
function Invoke-VxRestorePointListJob($Params) {
    Set-VxProgress 0.2 'Lese Wiederherstellungspunkte ...'
    $l = Get-VxRestorePoints
    $keep = Get-VxRestorePointKeep $l.items
    $extra = @(Get-VxExtraRestorePoints $l.items $keep).Count
    Set-VxProgress 1 'Fertig'
    return [ordered]@{
        ok = [bool]$l.ok; items = @($l.items); keep = $keep; extra = $extra
        baseline = (Get-VxBaselineDto); mode = (Get-VxRestorePointMode); message = [string]$l.message
    }
}

# Job 'restorepoint-clean': deletes every VELOX restore point except the one Get-VxRestorePointKeep
# picks and the manual ones. Restore points of Windows and other programs are never touched.
function Invoke-VxRestorePointCleanJob($Params) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.1 'Lese Wiederherstellungspunkte ...'
    $l = Get-VxRestorePoints
    if (-not $l.ok) { throw ('Die Wiederherstellungspunkte konnten nicht gelesen werden. ' + $l.message) }
    $keep = Get-VxRestorePointKeep $l.items
    $drop = @(Get-VxExtraRestorePoints $l.items $keep)
    $removed = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    if ($drop.Count -eq 0) {
        Write-VxLog 'info' 'Keine überflüssigen VELOX-Wiederherstellungspunkte gefunden.'
    } elseif ($ctx.Simulate) {
        $gone = @{}
        foreach ($d in $drop) { $gone[[string]$d.sequence] = $true; $removed++ }
        $ctx.Sim.rp.items = @(@($ctx.Sim.rp.items) | Where-Object { -not $gone.ContainsKey([string]$_.sequence) })
        Save-VxSim
        Write-VxLog 'info' ("[Testmodus] {0} Wiederherstellungspunkte nur aus der Testliste gelöscht." -f $removed)
    } else {
        Set-VxProgress 0.3 ('Lösche {0} Wiederherstellungspunkte ...' -f $drop.Count)
        # every deleted point drops a shadow copy (a few seconds each): the limit grows with the count
        $limit = [math]::Min(900, 60 + 15 * $drop.Count)
        $x = Invoke-VxIsolated -Script (Get-VxRestorePointRemoveScript @($drop | ForEach-Object { [long]$_.sequence })) -TimeoutSec $limit -Skippable -Step ('Lösche {0} Wiederherstellungspunkte' -f $drop.Count)
        $byseq = Get-VxRestorePointRemoveCodes $x.output
        if (-not $x.ok -and $x.error) { Write-VxFileLog 'warn' ('Wiederherstellungspunkte löschen: ' + $x.error) }
        foreach ($d in $drop) {
            $k = [string]$d.sequence
            if ($byseq.ContainsKey($k) -and $byseq[$k] -eq 0) { $removed++; continue }
            $failed++
            $why = 'nicht gelöscht'
            if ($x.timedOut) { $why = 'Zeitlimit erreicht' } elseif ($x.skipped) { $why = 'übersprungen' } elseif ($byseq.ContainsKey($k)) { $why = 'Windows-Fehlercode ' + $byseq[$k] }
            $errors.Add(('{0} ({1}): {2}' -f $d.description, (Format-VxIsoDate ([string]$d.created)), $why))
        }
    }
    if ($null -ne $keep) {
        # the point that stays is the baseline from now on
        $b = Get-VxProp $ctx.State 'restorePointBaseline'
        if ($null -eq $b -or $null -eq (Get-VxProp $b 'sequence') -or [long](Get-VxProp $b 'sequence') -ne [long]$keep.sequence) {
            $ctx.State.restorePointBaseline = @{ status = 'adopted'; created = $keep.created; sequence = $keep.sequence; description = $keep.description; attempts = 1; tried = (Get-VxNowIso) }
            Save-VxState
        }
    }
    if ($removed -gt 0) { Write-VxLog 'ok' ("{0} überflüssige VELOX-Wiederherstellungspunkte gelöscht." -f $removed) }
    foreach ($e in $errors) { Write-VxLog 'warn' $e }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ removed = $removed; failed = $failed; kept = $keep; errors = $errors.ToArray(); baseline = (Get-VxBaselineDto) }
}

# ================================================================== jobs: apply / revert

function Get-VxNeedsOf($Tweaks) {
    $n = [ordered]@{ explorer = $false; reboot = $false; logoff = $false }
    foreach ($t in @($Tweaks)) {
        $x = [string](Get-VxProp $t 'needs' 'none')
        if ($n.Contains($x)) { $n[$x] = $true }
    }
    return $n
}

function Test-VxTweakHasAction($Tweak, [string]$Type) {
    if ($null -eq $Tweak) { return $false }
    return (@(@($Tweak.actions) | Where-Object { [string](Get-VxProp $_ 'type') -eq $Type }).Count -gt 0)
}

# Power settings are stored per plan. Applying them before a plan switch in the same batch would
# write them into the plan that is about to be deactivated - so plans go first on apply and last
# on revert (the settings are then reverted in the plan they were applied to). Otherwise the
# order is kept.
function Get-VxPowerOrderedIds([string[]]$Ids, [string]$Mode) {
    $plans = New-Object System.Collections.Generic.List[string]
    $rest = New-Object System.Collections.Generic.List[string]
    foreach ($id in @($Ids)) {
        if (Test-VxTweakHasAction (Get-VxTweak $id) 'powerplan') { $plans.Add($id) } else { $rest.Add($id) }
    }
    if ($Mode -eq 'apply') { return @(@($plans) + @($rest)) }
    return @(@($rest) + @($plans))
}

# Every catalog tweak that is a power plan or a power setting (their status depends on the active plan).
function Get-VxPowerTweakIds {
    return @(@($global:VxCtx.Catalog.tweaks) | Where-Object { (Test-VxTweakHasAction $_ 'powersetting') -or (Test-VxTweakHasAction $_ 'powerplan') } | ForEach-Object { [string]$_.id })
}

# Re-reads the status of every power-plan / power-setting tweak of a finished batch: a plan switch
# later in the batch changes what the settings read back as.
function Update-VxPowerStatuses([string[]]$Ids, $Results = $null) {
    $ctx = $global:VxCtx
    $pw = @(@($Ids) | Where-Object { $t = Get-VxTweak $_; (Test-VxTweakHasAction $t 'powersetting') -or (Test-VxTweakHasAction $t 'powerplan') })
    if ($pw.Count -eq 0) { return }
    # A plan switch changes what EVERY power setting reads back as - also the tweaks that were not part of this batch
    # (they would keep a stale "default"/"applied" until the next scan: VELOX 3 found this with "PC optimieren" + "Alles rückgängig").
    if (@($pw | Where-Object { Test-VxTweakHasAction (Get-VxTweak $_) 'powerplan' }).Count -gt 0) { $pw = @(Get-VxPowerTweakIds) }
    foreach ($id in $pw) {
        try {
            $st = Get-VxTweakStatus (Get-VxTweak $id)
            if ($null -eq $st) { continue }
            $ctx.State.statuses[$id] = $st.status
            if ($null -ne $Results) { foreach ($r in @($Results)) { if ([string]$r.id -eq $id) { $r.status = $st.status } } }
        } catch { $null = $_ }
    }
}

# What an apply job is, for the restore point policy: 'preset', 'plan' (KI-Optimierer), 'toggles'
# or 'revert'. The UI may send params.purpose; older UIs are recognised by their label.
function Get-VxApplyPurpose($Params, [string]$Label, [string]$Mode) {
    if ($Mode -ne 'apply') { return 'revert' }
    $p = [string](Get-VxProp $Params 'purpose' '')
    if (@('preset', 'plan', 'toggles') -contains $p) { return $p }
    if ($Label -like 'Preset:*') { return 'preset' }
    if ($Label -like 'KI-Plan*') { return 'plan' }
    return 'toggles'
}

# One run of tweak changes in ONE journal: the building block of the Plan-Motor (core/Plan.ps1) and of the older
# 'apply' / 'revert' jobs. $Steps = @( @{ id; mode = 'apply'|'revert' } ... ) in the order they run.
# $Kind = the journal kind ('apply' | 'revert'), $Purpose = the restore point policy bucket (preset | plan | toggles | revert).
# Returns { results:[{ id, op, ok, status, error }], backupId, needs, restorePoint, timing }.
function Invoke-VxTweakRun($Steps, [string]$Label, [string]$Kind, [string]$Purpose) {
    $ctx = $global:VxCtx
    $swJob = [Diagnostics.Stopwatch]::StartNew()
    $steps = @($Steps)
    $ids = @($steps | ForEach-Object { [string]$_.id })
    $results = New-Object System.Collections.ArrayList
    $changedTweaks = New-Object System.Collections.ArrayList
    $timings = New-Object System.Collections.Generic.List[string]
    $J = New-VxJournal $Kind $Label
    Set-VxProgress 0.02 'Bereite Änderungen vor ...'
    $prepMs = [int]$swJob.ElapsedMilliseconds
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Invoke-VxAutoRestorePoint $Label $J $false $Purpose $ids.Count
    $rpMs = [int]$sw.ElapsedMilliseconds
    $sw.Restart()
    $n = 0
    $total = [math]::Max(1, $steps.Count)
    $tw = [Diagnostics.Stopwatch]::StartNew()
    $backupId = $null
    $needs = $null
    $tweaksMs = 0
    $finishMs = 0
    $per = 0
    try {
        foreach ($st in $steps) {
            Test-VxCancel
            $n++
            $id = [string]$st.id
            $mode = [string]$st.mode
            $op = 'on'
            $verb = 'Wende an'
            if ($mode -ne 'apply') { $op = 'off'; $verb = 'Setze zurück' }
            $t = Get-VxTweak $id
            if ($null -eq $t) {
                [void]$results.Add([ordered]@{ id = $id; op = $op; ok = $false; status = $null; error = 'Unbekannter Tweak.' })
                continue
            }
            Set-VxProgress (0.05 + 0.9 * ($n - 1) / $total) ("{0}: {1}" -f $verb, $t.name)
            $tw.Restart()
            $r = Invoke-VxTweakChange $t $mode $J
            $timings.Add(('  {0} {1}: {2} ms, {3} Änderungen' -f $mode, $id, $tw.ElapsedMilliseconds, $r.changed))
            if ($r.ok) {
                if ($r.changed -gt 0) { Write-VxLog 'ok' ("{0}: {1}" -f $t.name, $(if ($mode -eq 'apply') { 'angewendet' } else { 'zurückgesetzt' })) }
                else { Write-VxLog 'info' ("{0}: war schon so eingestellt" -f $t.name) }
            } else { Write-VxLog 'error' ("{0}: {1}" -f $t.name, $r.error) }
            if ($r.changed -gt 0) { [void]$changedTweaks.Add($t) }
            if ($null -ne $r.status) { $ctx.State.statuses[$id] = $r.status }
            [void]$results.Add([ordered]@{ id = $id; op = $op; ok = [bool]$r.ok; status = $r.status; error = $r.error })
        }
    } finally {
        $tweaksMs = [int]$sw.ElapsedMilliseconds
        $sw.Restart()
        Set-VxProgress 0.96 'Speichere Sicherung ...'
        $backupId = Complete-VxJournal $J
        try { Update-VxPowerStatuses $ids $results } catch { $null = $_ }
        try { Sync-VxBoostedGames } catch { $null = $_ }
        $needs = Get-VxNeedsOf $changedTweaks.ToArray()
        foreach ($k in @('explorer', 'reboot', 'logoff')) { if ($needs[$k]) { Add-VxNeeds $k } }
        # a tweak VELOX just changed (journalled) is VELOX's own or at default now, not foreign
        try {
            $okIds = @{}
            foreach ($x in $results) { if ($x.ok) { $okIds[[string]$x.id] = $true } }
            Update-VxForeignAfterTweaks @($changedTweaks | Where-Object { $okIds.ContainsKey([string]$_.id) })
        } catch { $null = $_ }
        Save-VxState
        Save-VxSim
        $finishMs = [int]$sw.ElapsedMilliseconds
        $all = [int]$swJob.ElapsedMilliseconds
        if ($n -gt 0) { $per = [math]::Round($tweaksMs / $n, 1) }
        Write-VxFileLog 'info' ("{0} '{1}': {2} Tweaks in {3} ms (Vorbereitung {4} ms, Wiederherstellungspunkt {5} ms, Tweaks {6} ms = {7} ms je Tweak, Abschluss {8} ms)" -f $Kind, $Label, $n, $all, $prepMs, $rpMs, $tweaksMs, $per, $finishMs)
        foreach ($line in $timings) { Write-VxFileLog 'info' $line }
    }
    return [ordered]@{
        results = $results.ToArray(); backupId = $backupId; needs = $needs; restorePoint = [bool]$J.restorePoint
        timing = [ordered]@{ prepMs = $prepMs; restorePointMs = $rpMs; tweaksMs = $tweaksMs; finishMs = $finishMs; perTweakMs = $per }
    }
}

# Jobs 'apply' / 'revert': one direction, ids in the caller's order (power plans first on apply, last on revert).
# Kept for callers of the HTTP API of VELOX <= 3; the UI goes through 'plan-apply' (core/Plan.ps1), which uses the
# same Invoke-VxTweakRun.
function Invoke-VxApplyJob($Params, [string]$Mode) {
    $ids = @(@(Get-VxProp $Params 'ids' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    $ids = @(Get-VxPowerOrderedIds $ids $Mode)
    $label = [string](Get-VxProp $Params 'label' '')
    if (-not $label) { if ($Mode -eq 'apply') { $label = 'Tweaks anwenden' } else { $label = 'Tweaks zurücksetzen' } }
    $m = 'revert'
    if ($Mode -eq 'apply') { $m = 'apply' }
    $steps = @($ids | ForEach-Object { @{ id = $_; mode = $m } })
    $run = Invoke-VxTweakRun $steps $label $Mode (Get-VxApplyPurpose $Params $label $Mode)
    Set-VxProgress 1 'Fertig'
    $rows = @(@($run.results) | ForEach-Object { [ordered]@{ id = $_.id; ok = $_.ok; status = $_.status; error = $_.error } })
    return [ordered]@{ results = $rows; backupId = $run.backupId; needs = $run.needs; timing = $run.timing }
}

# ================================================================== restore

function Restore-VxEntry($J, $E) {
    $op = [string](Get-VxProp $E 'op')
    $before = Get-VxProp $E 'before'
    switch ($op) {
        # ---- KI-Spiel-Tuner (core/Tuner.ps1): a game settings file goes back to its backed-up bytes
        'gamecfg' { Restore-VxTunerFileEntry $J $E }
        'reg' {
            if ($null -ne $before -and (Get-VxProp $before 'exists') -eq $true) {
                $val = Get-VxProp $before 'value'
                $kind = [string](Get-VxProp $before 'kind')
                if ($kind -eq 'MultiString') { $val = [string[]]@($val) }
                if (@('DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary') -notcontains $kind) { throw "Registry-Typ '$kind' kann nicht wiederhergestellt werden." }
                $null = Set-VxRegJ $J ([string]$E.path) ([string]$E.name) $kind $val 'restore'
            } else {
                $null = Set-VxRegJ $J ([string]$E.path) ([string]$E.name) $null $null 'restore'
            }
        }
        'regkey' {
            $tree = Get-VxProp $E 'tree'
            $null = Set-VxRegKeyJ $J ([string]$E.path) ([bool]$before) 'restore' $tree
        }
        'service' {
            if ($null -eq $before) { return }
            $b = [string]$before
            if (@('Automatic', 'AutomaticDelayed', 'Manual', 'Disabled') -notcontains $b) { throw "Starttyp '$b' kann nicht gesetzt werden." }
            $startNow = ($b -eq 'Automatic' -or $b -eq 'AutomaticDelayed')
            $null = Set-VxServiceJ $J ([string]$E.name) $b $false $startNow 'restore'
        }
        'maintask' { Restore-VxMaintEntry $J $E }
        # ---- Netzwerk-Optimierer (core/Network.ps1): DNS per adapter, MTU, TCP auto-tuning, DSCP policy, hosts
        'netcfg' { Restore-VxNetCfgEntry $J $E }
        'biosset' { Restore-VxBiosSetEntry $J $E }   # VELOX 4 step D: a BIOS setting written through the vendor interface (core/BiosVendor.ps1)
        'task' { $null = Set-VxTaskJ $J ([string]$E.path) ([bool]$before) 'restore' }
        'bcd' { $null = Set-VxBcdJ $J ([string]$E.name) $before 'restore' }
        'powerplan' { if ($before) { $null = Set-VxPlanJ $J ([string]$before) 'restore' } }
        'powersetting' {
            # back into the plan it was changed in (older journals have no scheme: the active plan)
            $null = Set-VxPowerSettingJ $J ([string]$E.subgroup) ([string]$E.setting) (Get-VxProp $before 'ac') (Get-VxProp $before 'dc') $null 'restore' ([string](Get-VxProp $E 'scheme' ''))
        }
        'feature' { $null = Set-VxFeatureJ $J ([string]$E.name) ([bool]$before) 'restore' }
        'ps' {
            $t = Get-VxTweak ([string]$E.tweakId)
            if ($null -eq $t) { throw ("Tweak '{0}' gibt es nicht mehr." -f $E.tweakId) }
            $idx = [int](Get-VxProp $E 'index' 0)
            $acts = @($t.actions)
            if ($idx -ge $acts.Count) { throw 'Skript-Aktion nicht gefunden.' }
            $opposite = 'revert'
            if ([string]$E.mode -eq 'revert') { $opposite = 'apply' }
            $null = Invoke-VxPsAction $J $acts[$idx] $t $idx $opposite
        }
        'startup' {
            # kept for completeness: startup changes are journalled as reg entries
            return
        }
        default { throw "Eintrag '$op' kann nicht automatisch rückgängig gemacht werden." }
    }
}

function Invoke-VxRestoreJob($Params) {
    $ctx = $global:VxCtx
    $id = [string](Get-VxProp $Params 'backupId')
    $b = Read-VxBackup $id
    if ($null -eq $b) { throw 'Diese Sicherung wurde nicht gefunden.' }
    if ([bool](Get-VxProp $b 'simulate' $false) -ne [bool]$ctx.Simulate) {
        if ($ctx.Simulate) { throw 'Diese Sicherung stammt aus dem echten Modus und kann im Testmodus nicht wiederhergestellt werden.' }
        throw 'Diese Sicherung stammt aus dem Testmodus – dort wurde am PC nichts verändert.'
    }
    $entries = @(Get-VxProp $b 'entries' @())
    # backups live in a user-writable folder, so a journal is untrusted input: only entries that
    # VELOX itself can produce are replayed with admin rights
    $allow = Get-VxRestoreAllowList
    $J = New-VxJournal 'restore' ('Wiederherstellung: ' + [string]$b.label)
    Invoke-VxAutoRestorePoint ('Wiederherstellung ' + $id) $J $false 'restore'
    $restored = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    $total = [math]::Max(1, $entries.Count)
    $n = 0
    $touched = @{}
    $planRestored = $false
    try {
        for ($i = $entries.Count - 1; $i -ge 0; $i--) {
            Test-VxCancel
            $n++
            $e = $entries[$i]
            Set-VxProgress (0.05 + 0.9 * $n / $total) ('Stelle wieder her: ' + (Get-VxEntryLabel $e))
            $deny = Test-VxEntryAllowed $e $allow
            if ($deny) {
                $failed++
                $msg = (Get-VxEntryLabel $e) + ': ' + $deny
                $errors.Add($msg)
                Write-VxLog 'warn' $msg
                continue
            }
            if (-not (Test-VxEntryRestorable $e)) {
                $failed++
                $msg = 'Nicht wiederherstellbar: ' + (Get-VxEntryLabel $e)
                if ([string](Get-VxProp $e 'op') -eq 'appx') { $msg = ('App {0} muss über den Microsoft Store neu installiert werden.' -f (Get-VxProp $e 'package')) }
                $errors.Add($msg)
                Write-VxLog 'warn' $msg
                continue
            }
            try {
                Restore-VxEntry $J $e
                $restored++
                if ([string](Get-VxProp $e 'op') -eq 'powerplan') { $planRestored = $true }
                $tid = [string](Get-VxProp $e 'tweakId')
                if ($tid -and $tid -ne 'restore') { $touched[$tid] = $true }
            } catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $failed++
                $m = (Get-VxEntryLabel $e) + ': ' + (Get-VxErrorText $_)
                $errors.Add($m)
                Write-VxLog 'error' $m
            }
        }
    } finally {
        $null = Complete-VxJournal $J
        try { Update-VxStatuses -Ids @($touched.Keys) } catch { $null = $_ }
        # the plan changed back: the power settings of other tweaks read differently now
        if ($planRestored) { try { Update-VxPowerStatuses @(Get-VxPowerTweakIds) } catch { $null = $_ } }
        try { Sync-VxBoostedGames } catch { $null = $_ }
        Save-VxState
        Save-VxSim
    }
    Write-VxLog 'ok' ("{0} Einträge wiederhergestellt, {1} fehlgeschlagen." -f $restored, $failed)
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ restored = $restored; failed = $failed; errors = $errors.ToArray() }
}

function Get-VxEntryLabel($E) {
    $op = [string](Get-VxProp $E 'op')
    switch ($op) {
        'gamecfg' { return (Get-VxTunerEntryLabel $E) }
        'reg' { return ('{0}\{1}' -f $E.path, $E.name) }
        'regkey' { return [string]$E.path }
        'service' { return ('Dienst ' + $E.name) }
        'maintask' { return ('Wartung ' + $E.item) }
        'task' { return ('Aufgabe ' + $E.path) }
        'bcd' { return ('Boot-Wert ' + $E.name) }
        'powerplan' { return 'Energieplan' }
        'powersetting' { return 'Energieoption' }
        'feature' { return ('Windows-Feature ' + $E.name) }
        'ps' { return ('Skript ' + $E.tweakId) }
        'appx' { return ('App ' + $E.package) }
        'cmd' { return ('Befehl ' + $E.id) }
        'netcfg' { return (Get-VxNetCfgLabel $E) }
        'biosset' { return (Get-VxBiosSetLabel $E) }
    }
    return $op
}

# ================================================================== restore: what may be replayed

# Everything a VELOX journal can legitimately contain, built from the loaded catalog + detweak list
# and the fixed places the startup manager and game booster write to.
function Get-VxRestoreAllowList {
    $ctx = $global:VxCtx
    $a = @{
        reg = (New-Object System.Collections.ArrayList); keys = (New-Object System.Collections.ArrayList)
        svc = @{}; task = @{}; bcd = @{}; feature = @{}; pws = @{}
    }
    $addReg = { param([string]$path, [string]$name) [void]$a.reg.Add(@{ rx = (ConvertTo-VxKeyRegex $path); name = $name }) }
    foreach ($t in @($ctx.Catalog.tweaks)) {
        foreach ($x in @($t.actions)) {
            switch ([string](Get-VxProp $x 'type')) {
                'reg' { & $addReg ([string]$x.path) ([string]$x.name) }
                'regkey' { [void]$a.keys.Add((ConvertTo-VxKeyRegex ([string]$x.path))) }
                'service' { $a.svc[([string]$x.name).ToLowerInvariant()] = $true }
                'task' { $a.task[([string]$x.path).ToLowerInvariant()] = $true }
                'bcd' { $a.bcd[([string]$x.name).ToLowerInvariant()] = $true }
                'feature' { $a.feature[([string]$x.name).ToLowerInvariant()] = $true }
                'powersetting' { $a.pws[([string]$x.subgroup + '|' + [string]$x.setting).ToLowerInvariant()] = $true }
            }
        }
    }
    $dt = $ctx.Catalog.detweak
    if ($null -ne $dt) {
        foreach ($r in @(Get-VxProp $dt 'registry' @())) { & $addReg ([string]$r.path) ([string]$r.name) }
        foreach ($r in @(Get-VxProp $dt 'registryKeys' @())) { [void]$a.keys.Add((ConvertTo-VxKeyRegex ([string]$r.path))) }
        foreach ($r in @(Get-VxProp $dt 'services' @())) { $a.svc[([string]$r.name).ToLowerInvariant()] = $true }
        foreach ($r in @(Get-VxProp $dt 'tasks' @())) { $a.task[([string]$r.path).ToLowerInvariant()] = $true }
        foreach ($r in @(Get-VxProp $dt 'bcd' @())) { $a.bcd[([string]$r.name).ToLowerInvariant()] = $true }
    }
    # startup manager (Task-Manager style StartupApproved values)
    [void]$a.reg.Add(@{ rx = '^(hkcu|hklm)\\software\\microsoft\\windows\\currentversion\\explorer\\startupapproved\\[^\\]+$'; name = $null })
    # game booster: IFEO priority, GPU preference, fullscreen optimisation flag
    $ifeo = '^hklm\\software\\microsoft\\windows nt\\currentversion\\image file execution options\\[^\\]+\\perfoptions$'
    [void]$a.reg.Add(@{ rx = $ifeo; name = 'CpuPriorityClass' })
    [void]$a.keys.Add($ifeo)
    [void]$a.reg.Add(@{ rx = '^hkcu\\software\\microsoft\\directx\\usergpupreferences$'; name = $null })
    [void]$a.reg.Add(@{ rx = '^hkcu\\software\\microsoft\\windows nt\\currentversion\\appcompatflags\\layers$'; name = $null })
    return $a
}

function Test-VxAllowedRegKey([string]$Path, $Allow) {
    $lp = ([string]$Path).ToLowerInvariant()
    foreach ($rx in $Allow.keys) { if ($lp -match $rx) { return $true } }
    return $false
}

# $null when the journal entry may be replayed, else a German reason why it is refused.
function Test-VxEntryAllowed($E, $Allow) {
    $no = 'passt zu keiner VELOX-Einstellung und wird aus Sicherheitsgründen nicht wiederhergestellt.'
    $op = [string](Get-VxProp $E 'op')
    switch ($op) {
        'gamecfg' { return (Test-VxTunerFileEntryAllowed $E) }
        'reg' {
            $lp = ([string](Get-VxProp $E 'path')).ToLowerInvariant()
            $nm = [string](Get-VxProp $E 'name')
            foreach ($r in $Allow.reg) {
                if ($lp -match $r.rx -and ($null -eq $r.name -or [string]::Equals([string]$r.name, $nm, [StringComparison]::OrdinalIgnoreCase))) { return $null }
            }
            # values inside a key tree VELOX deletes / re-creates (journalled when a restore overwrites them)
            $k = $lp
            while ($k) {
                if (Test-VxAllowedRegKey $k $Allow) { return $null }
                $k = Get-VxRegParent $k
            }
            return $no
        }
        'regkey' {
            $path = [string](Get-VxProp $E 'path')
            if (-not (Test-VxAllowedRegKey $path $Allow)) { return $no }
            # a journalled tree may only re-create keys below that same key
            $tree = Get-VxProp $E 'tree'
            $stack = New-Object System.Collections.Stack
            if ($null -ne $tree) { $stack.Push($tree) }
            $root = $path.ToLowerInvariant()
            while ($stack.Count -gt 0) {
                $n = $stack.Pop()
                $tp = ([string](Get-VxProp $n 'path')).ToLowerInvariant()
                if ($tp -ne $root -and -not $tp.StartsWith($root + '\')) { return $no }
                foreach ($k in @(Get-VxProp $n 'keys' @())) { if ($null -ne $k) { $stack.Push($k) } }
            }
            return $null
        }
        'service' { if ($Allow.svc.ContainsKey(([string](Get-VxProp $E 'name')).ToLowerInvariant())) { return $null }; return $no }
        'netcfg' { return (Test-VxNetCfgEntryAllowed $E) }
        'biosset' { return (Test-VxBiosSetEntryAllowed $E) }
        'maintask' { if ((Get-VxMaintItemIds) -ccontains [string](Get-VxProp $E 'item')) { return $null }; return $no }
        'task' { if ($Allow.task.ContainsKey(([string](Get-VxProp $E 'path')).ToLowerInvariant())) { return $null }; return $no }
        'bcd' { if ($Allow.bcd.ContainsKey(([string](Get-VxProp $E 'name')).ToLowerInvariant())) { return $null }; return $no }
        'feature' { if ($Allow.feature.ContainsKey(([string](Get-VxProp $E 'name')).ToLowerInvariant())) { return $null }; return $no }
        'powersetting' {
            $k = ([string](Get-VxProp $E 'subgroup') + '|' + [string](Get-VxProp $E 'setting')).ToLowerInvariant()
            if (-not $Allow.pws.ContainsKey($k)) { return $no }
            $sch = [string](Get-VxProp $E 'scheme' '')
            if ($sch -and $sch -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { return $no }
            return $null
        }
        'powerplan' {
            $b = [string](Get-VxProp $E 'before' '')
            if ($b -and $b -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { return $no }
            return $null
        }
        # resolved through the catalog by id; the not-restorable kinds are reported separately
        default { return $null }
    }
}

# ================================================================== simulate overlay persistence

function Save-VxSim {
    $ctx = $global:VxCtx
    if (-not $ctx.Simulate) { return }
    try {
        $copy = @{}
        foreach ($k in @($ctx.Sim.Keys)) { $copy[$k] = $ctx.Sim[$k] }
        Write-VxJsonFile -Path (Get-VxDataPath 'sim-state.json') -InputObject $copy
    } catch { Write-VxLog 'warn' ('sim-state.json konnte nicht gespeichert werden: ' + $_.Exception.Message) }
}

# Loads the overlay; off Windows seeds "foreign tweaks" on first start or with -Reset.
function Import-VxSim([bool]$Reset = $false) {
    $ctx = $global:VxCtx
    $path = Get-VxDataPath 'sim-state.json'
    $ctx.Sim.Clear()
    if (-not $Reset -and [IO.File]::Exists($path)) {
        try {
            $h = ConvertTo-VxHashtable (Read-VxJsonFile $path)
            if ($h -is [hashtable]) { foreach ($k in @($h.Keys)) { $ctx.Sim[$k] = $h[$k] } }
        } catch { Write-VxLog 'warn' ('sim-state.json unlesbar, starte neu: ' + $_.Exception.Message) }
    }
    foreach ($k in @('reg', 'svc', 'task', 'bcd', 'power', 'pws', 'feature', 'appx', 'ps')) {
        if (-not ($ctx.Sim[$k] -is [hashtable])) { $ctx.Sim[$k] = @{} }
    }
    # overlays written by older versions
    Repair-VxSimRegValues
    Repair-VxSimPowerSettings
    if (-not $ctx.Windows -and -not $ctx.Sim.ContainsKey('seeded')) {
        Initialize-VxSimSeed
        $ctx.Sim.seeded = $true
        Save-VxSim
    }
}

# Foreign tweaks + autostart entries so the Detweak and Apps pages have something to show.
function Initialize-VxSimSeed {
    Set-VxSimRegValue 'HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' 'DWord' 38
    Set-VxSimRegValue 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' 'SystemResponsiveness' 'DWord' 0
    Set-VxSimRegValue 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\GTA5.exe\PerfOptions' 'CpuPriorityClass' 'DWord' 3
    $global:VxCtx.Sim.bcd['useplatformclock'] = 'Yes'
    $global:VxCtx.Sim.svc['sysmain'] = 'Disabled'
    $run = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run'
    Set-VxSimRegValue $run 'Discord' 'String' '"C:\Users\Gamer\AppData\Local\Discord\Update.exe" --processStart Discord.exe'
    Set-VxSimRegValue $run 'Steam' 'String' '"C:\Program Files (x86)\Steam\steam.exe" -silent'
    Set-VxSimRegValue $run 'Spotify' 'String' '"C:\Users\Gamer\AppData\Roaming\Spotify\Spotify.exe" /minimized'
    Set-VxSimRegValue $run 'OneDrive' 'String' '"C:\Program Files\Microsoft OneDrive\OneDrive.exe" /background'
    Set-VxSimRegValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' 'SecurityHealth' 'ExpandString' '%windir%\system32\SecurityHealthSystray.exe'
    Set-VxSimRegValue 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' 'RtkAudUService' 'String' '"C:\Windows\System32\DriverStore\FileRepository\realtekservice.inf_amd64\RtkAudUService64.exe" -background'
    Set-VxSimRegValue 'HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' 'EpicGamesLauncher' 'String' '"C:\Program Files (x86)\Epic Games\Launcher\Portal\Binaries\Win32\EpicGamesLauncher.exe" -silent'
    # Spotify is already disabled in Task Manager
    Set-VxSimRegValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' 'Spotify' 'Binary' '030000005A1B3C4D5E6F7001'
}
