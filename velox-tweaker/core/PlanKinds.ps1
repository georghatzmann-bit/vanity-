# VELOX - core/PlanKinds.ps1
# Plan-Motor, part 2 (docs/V4-ARCHITECTURE.md section 4, "reserved kinds"): the plan item kinds besides catalog tweaks
# and one-shot actions. Each kind is a thin front for the executor that already exists - nothing is duplicated, every
# executor keeps its own journal, and the run record of core/Plan.ps1 collects the journals so ONE undo takes them back.
#
#   { kind:'startup',   id:'<Ort>|<Name>', op:'on'|'off' }                              Autostart-Eintrag   (Extras: startup-set)
#   { kind:'netcfg',    id:'autotuning'|'flushdns'|'dns'|'mtu'|'qos'|'qos-remove', value? }  Netzwerk      (Network: net-apply)
#   { kind:'gameboost', id:'<Spiel-ID>', op:'on'|'off', priority?, gpu?, fso? }          Spiele-Boost        (Extras: game-boost)
#   { kind:'gamecfg',   id:'<Spiel-ID>', level:'auto'|'custom'|'off', effects? }         Spiel-Profil        (GamesBoost: game-profile-apply)
#   { kind:'maintask',  id:'clean'|'doctor'|'score'|'update' }                           Wartungsaufgabe     (Maintenance: maintenance-run)
#
#   Get-VxPlanExtraKinds        the kinds of this file
#   ConvertTo-VxPlanExtra       checks ONE item against this PC (read-only) -> { state; reason; row; item }
#   Invoke-VxPlanExtras         runs the extras of a plan, kind by kind -> { results; journals }
#   Get-VxPlanMeasureSnapshot   the measuring step of an autopilot run (PC-Score, read-only)
# Only function definitions.

function Get-VxPlanExtraKinds { return @('startup', 'netcfg', 'gameboost', 'gamecfg', 'maintask') }

function New-VxPlanExtraResult([string]$State, [string]$Reason, $Row = $null, $Item = $null) {
    return [ordered]@{ state = $State; reason = $Reason; row = $Row; item = $Item }
}

function New-VxPlanExtraRow([string]$Kind, [string]$Id, [string]$Op, [string]$Name, [string]$Detail, [string]$Risk, [string]$Needs, [string]$Category) {
    return [ordered]@{ kind = $Kind; id = $Id; op = $Op; name = $Name; detail = $Detail; risk = $Risk; needs = $Needs; category = $Category; removes = $false }
}

# Checks one extra item. $Cache is a per-preview hashtable (the startup list is read once).
function ConvertTo-VxPlanExtra([string]$Kind, $It, $Cache) {
    switch ($Kind) {
        'startup' { return (ConvertTo-VxPlanStartup $It $Cache) }
        'netcfg' { return (ConvertTo-VxPlanNetcfg $It) }
        'gameboost' { return (ConvertTo-VxPlanGameBoost $It) }
        'gamecfg' { return (ConvertTo-VxPlanGameCfg $It) }
        'maintask' { return (ConvertTo-VxPlanMaintask $It) }
    }
    return (New-VxPlanExtraResult 'rejected' ("Die Art '{0}' kennt der Plan-Motor nicht." -f $Kind))
}

# ------------------------------------------------------------------ startup

function ConvertTo-VxPlanStartup($It, $Cache) {
    $id = [string](Get-VxProp $It 'id' '')
    $op = [string](Get-VxProp $It 'op' 'off')
    if (@('on', 'off') -notcontains $op) { return (New-VxPlanExtraResult 'rejected' 'Unbekannte Richtung.') }
    if ($id -notmatch '^[A-Za-z0-9_-]{1,40}\|[^\x00-\x1F|]{1,200}$') { return (New-VxPlanExtraResult 'rejected' 'Ungültige Autostart-Kennung.') }
    if (-not $Cache.ContainsKey('startup')) { $Cache['startup'] = @(Get-VxStartupItems) }
    $e = @($Cache['startup'] | Where-Object { [string]$_.id -eq $id })[0]
    if ($null -eq $e) { return (New-VxPlanExtraResult 'rejected' 'Diesen Autostart-Eintrag gibt es nicht (mehr).') }
    $want = ($op -eq 'on')
    if ([bool]$e.enabled -eq $want) { return (New-VxPlanExtraResult 'done' '' $null ([ordered]@{ kind = 'startup'; id = $id; op = $op })) }
    $row = New-VxPlanExtraRow 'startup' $id $op ([string]$e.name) ('Autostart – ' + [string]$e.location) 'safe' 'none' 'startup'
    return (New-VxPlanExtraResult 'will' '' $row ([ordered]@{ kind = 'startup'; id = $id; op = $op }))
}

# ------------------------------------------------------------------ netcfg

function ConvertTo-VxPlanNetcfg($It) {
    $id = [string](Get-VxProp $It 'id' '')
    $v = Get-VxProp $It 'value'
    $item = [ordered]@{ kind = 'netcfg'; id = $id }
    switch ($id) {
        'autotuning' {
            $row = New-VxPlanExtraRow 'netcfg' $id 'on' 'TCP-Empfangspuffer auf „normal“' 'Netzwerk' 'safe' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
        'flushdns' {
            $row = New-VxPlanExtraRow 'netcfg' $id 'on' 'DNS-Zwischenspeicher leeren' 'Netzwerk' 'safe' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
        'dns' {
            $servers = @(@(Get-VxProp $v 'servers' @()) | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
            if ($servers.Count -gt 4) { return (New-VxPlanExtraResult 'rejected' 'Höchstens vier DNS-Server.') }
            foreach ($s in $servers) {
                $ip = $null
                if (-not [Net.IPAddress]::TryParse($s, [ref]$ip) -or $s.Length -gt 45) { return (New-VxPlanExtraResult 'rejected' ("'{0}' ist keine gültige IP-Adresse." -f (Get-VxPlanCleanText $s 40))) }
            }
            $ad = Get-VxProp $v 'adapters' 'all'
            $guids = @()
            if ($ad -is [string]) { if ([string]$ad -ne 'all') { return (New-VxPlanExtraResult 'rejected' 'Ungültige Adapter-Angabe.') } }
            else {
                $guids = @(@($ad) | ForEach-Object { [string]$_ })
                foreach ($g in $guids) { if ($g -notmatch '^\{?[0-9a-fA-F-]{36}\}?$') { return (New-VxPlanExtraResult 'rejected' 'Ungültige Adapter-Kennung.') } }
            }
            $item['value'] = [ordered]@{ servers = $servers; adapters = $(if ($guids.Count -gt 0) { $guids } else { 'all' }) }
            $name = 'DNS wieder automatisch (vom Router)'
            if ($servers.Count -gt 0) { $name = 'DNS-Server: ' + ($servers -join ', ') }
            $row = New-VxPlanExtraRow 'netcfg' $id 'on' $name 'Netzwerk' 'moderate' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
        'mtu' {
            $guid = [string](Get-VxProp $v 'guid' '')
            $mtu = 0
            if (-not [int]::TryParse([string](Get-VxProp $v 'mtu' ''), [ref]$mtu) -or $mtu -lt 576 -or $mtu -gt 9000) { return (New-VxPlanExtraResult 'rejected' 'Die MTU muss zwischen 576 und 9000 liegen.') }
            if ($guid -notmatch '^\{?[0-9a-fA-F-]{36}\}?$') { return (New-VxPlanExtraResult 'rejected' 'Ungültige Adapter-Kennung.') }
            $item['value'] = [ordered]@{ guid = $guid; mtu = $mtu }
            $row = New-VxPlanExtraRow 'netcfg' $id 'on' ('MTU auf ' + $mtu) 'Netzwerk' 'moderate' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
        'qos' {
            $exe = [string](Get-VxProp $v 'exe' '')
            $dscp = -1
            if ($exe -notmatch '^[A-Za-z0-9_. -]{1,64}\.exe$') { return (New-VxPlanExtraResult 'rejected' 'Ungültiger Programmname.') }
            if (-not [int]::TryParse([string](Get-VxProp $v 'dscp' ''), [ref]$dscp) -or $dscp -lt 0 -or $dscp -gt 63) { return (New-VxPlanExtraResult 'rejected' 'DSCP muss zwischen 0 und 63 liegen.') }
            $item['value'] = [ordered]@{ exe = $exe; dscp = $dscp }
            $row = New-VxPlanExtraRow 'netcfg' $id 'on' ('Netzwerk-Priorität für ' + $exe) ('DSCP ' + $dscp) 'safe' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
        'qos-remove' {
            $nm = [string](Get-VxProp $v 'name' '')
            if ($nm -notmatch '^[A-Za-z0-9_. -]{1,80}$') { return (New-VxPlanExtraResult 'rejected' 'Ungültiger Regelname.') }
            $item['value'] = [ordered]@{ name = $nm }
            $row = New-VxPlanExtraRow 'netcfg' $id 'off' ('Netzwerk-Regel „' + $nm + '“ entfernen') 'Netzwerk' 'safe' 'none' 'network'
            return (New-VxPlanExtraResult 'will' '' $row $item)
        }
    }
    return (New-VxPlanExtraResult 'rejected' 'Unbekannte Netzwerk-Einstellung.')
}

# ------------------------------------------------------------------ games

function Get-VxPlanGame([string]$Id) {
    if (-not (Test-VxGameId $Id)) { return $null }
    try { return (Get-VxGameEntryById $Id) } catch { return $null }
}

function ConvertTo-VxPlanGameBoost($It) {
    $id = [string](Get-VxProp $It 'id' '')
    $op = [string](Get-VxProp $It 'op' 'on')
    if (@('on', 'off') -notcontains $op) { return (New-VxPlanExtraResult 'rejected' 'Unbekannte Richtung.') }
    $E = Get-VxPlanGame $id
    if ($null -eq $E) { return (New-VxPlanExtraResult 'rejected' 'Dieses Spiel kennt VELOX nicht – suche zuerst nach Spielen.') }
    $path = [string](Get-VxProp $E 'path' '')
    if (-not (Test-VxExePath $path)) { return (New-VxPlanExtraResult 'na' 'Der Pfad zur .exe des Spiels ist unbekannt.') }
    $want = [ordered]@{ priority = ($op -eq 'on'); gpu = ($op -eq 'on'); fso = ($op -eq 'on') }
    if ($op -eq 'on') { foreach ($k in @('priority', 'gpu', 'fso')) { if ($null -ne (Get-VxProp $It $k)) { $want[$k] = [bool](Get-VxProp $It $k) } } }
    $cur = Get-VxGameBoostState $path
    $same = ($cur.priority -eq $want.priority -and $cur.gpu -eq $want.gpu -and $cur.fso -eq $want.fso)
    $item = [ordered]@{ kind = 'gameboost'; id = $id; op = $op; priority = [bool]$want.priority; gpu = [bool]$want.gpu; fso = [bool]$want.fso }
    if ($same) { return (New-VxPlanExtraResult 'done' '' $null $item) }
    $parts = @()
    if ($want.priority) { $parts += 'CPU-Priorität' }
    if ($want.gpu) { $parts += 'starke Grafikkarte' }
    if ($want.fso) { $parts += 'Vollbild-Optimierung aus' }
    $detail = 'Alle Boosts aus'
    if ($parts.Count -gt 0) { $detail = $parts -join ' · ' }
    $risk = 'safe'
    if ($want.priority) { $risk = 'moderate' }
    $row = New-VxPlanExtraRow 'gameboost' $id $op ('Spiele-Boost: ' + [string]$E.name) $detail $risk 'none' 'games'
    return (New-VxPlanExtraResult 'will' '' $row $item)
}

function ConvertTo-VxPlanGameCfg($It) {
    $id = [string](Get-VxProp $It 'id' '')
    $level = [string](Get-VxProp $It 'level' 'auto')
    if (@('auto', 'custom', 'off') -notcontains $level) { return (New-VxPlanExtraResult 'rejected' 'Die Stufe „KI“ startest du mit der automatischen Optimierung des Spiels.') }
    $E = Get-VxPlanGame $id
    if ($null -eq $E) { return (New-VxPlanExtraResult 'rejected' 'Dieses Spiel kennt VELOX nicht – suche zuerst nach Spielen.') }
    $item = [ordered]@{ kind = 'gamecfg'; id = $id; level = $level }
    $effects = Get-VxProp $It 'effects'
    $tog = $null
    if ($null -ne $effects) {
        $tog = ConvertTo-VxBoostToggles $effects
        $item['effects'] = $tog
    }
    $state = Get-VxBoostGameState $id
    $goal = [string]$state.goal
    $toggles = @{}
    if ($level -eq 'custom') {
        if ($null -ne $tog) { $toggles = $tog } else { foreach ($k in @($state.toggles.Keys)) { $toggles[$k] = [bool]$state.toggles[$k] } }
    }
    $dto = Get-VxBoostProfileDto $E $level $toggles $goal
    $eff = @($dto.effects)
    $apply = @($eff | Where-Object { $_.selected -and -not $_.applied -and -not $_.na -and [string]$_.kind -ne 'advise' })
    $drop = @($eff | Where-Object { -not $_.selected -and $_.byVelox -and [string]$_.kind -ne 'advise' })
    if ($apply.Count + $drop.Count -eq 0) { return (New-VxPlanExtraResult 'done' '' $null $item) }
    $risk = 'safe'
    if (@($apply | Where-Object { [string]$_.risk -ne 'safe' }).Count -gt 0) { $risk = 'moderate' }
    $lv = @{ auto = 'Auto'; custom = 'Angepasst'; off = 'Aus' }[$level]
    $detail = ('{0}: {1} Wirkung(en) an, {2} zurück' -f $lv, $apply.Count, $drop.Count)
    $row = New-VxPlanExtraRow 'gamecfg' $id $(if ($level -eq 'off') { 'off' } else { 'on' }) ('Spiel-Profil: ' + [string]$E.name) $detail $risk 'none' 'games'
    return (New-VxPlanExtraResult 'will' '' $row $item)
}

# ------------------------------------------------------------------ maintask

function ConvertTo-VxPlanMaintask($It) {
    $id = [string](Get-VxProp $It 'id' '')
    if ((Get-VxMaintItemIds) -cnotcontains $id) { return (New-VxPlanExtraResult 'rejected' 'Diese Wartungsaufgabe gibt es nicht.') }
    $def = @(Get-VxMaintItems | Where-Object { [string]$_.id -eq $id })[0]
    $row = New-VxPlanExtraRow 'maintask' $id 'on' ('Wartung: ' + [string]$def.name) ([string]$def.desc) 'safe' 'none' 'maintenance'
    return (New-VxPlanExtraResult 'will' '' $row ([ordered]@{ kind = 'maintask'; id = $id }))
}

# ------------------------------------------------------------------ run

function Get-VxPlanCleanText([string]$Text, [int]$Max = 60) {
    $t = [regex]::Replace([string]$Text, '[\x00-\x1F<>"]', ' ')
    if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max) }
    return $t
}

# Journals written between two moments (oldest first). The job worker runs one job at a time, so nothing else writes meanwhile.
function Get-VxPlanNewJournals($Before) {
    $set = @{}
    foreach ($b in @($Before)) { $set[[string]$b] = $true }
    return @(@(Get-VxBackupIds | Where-Object { -not $set.ContainsKey([string]$_) }) | Sort-Object)
}

# Journals that can really be taken back (a clean-up journal has nothing to restore).
function Get-VxPlanRestorableJournals($Ids) {
    $out = New-Object System.Collections.ArrayList
    foreach ($id in @($Ids)) {
        try {
            $b = Read-VxBackup ([string]$id)
            if ($null -ne $b -and @(@(Get-VxProp $b 'entries' @()) | Where-Object { Test-VxEntryRestorable $_ }).Count -gt 0) { [void]$out.Add([string]$id) }
        } catch { $null = $_ }
    }
    return $out.ToArray()
}

function New-VxPlanExtraOutcome($It, [bool]$Ok, [string]$Err, [string]$Summary) {
    return [ordered]@{ kind = [string]$It.kind; id = [string]$It.id; op = [string](Get-VxProp $It 'op' ''); ok = $Ok; error = $Err; summary = $Summary }
}

# Runs the extras of a plan, kind by kind. Returns @{ results; journals } - journals = every journal the executors wrote.
function Invoke-VxPlanExtras($Extras, [string]$Label) {
    $results = New-Object System.Collections.ArrayList
    $journals = New-Object System.Collections.ArrayList
    $all = @($Extras)
    foreach ($kind in @('startup', 'netcfg', 'gameboost', 'gamecfg', 'maintask')) {
        $items = @($all | Where-Object { [string]$_.kind -eq $kind })
        if ($items.Count -eq 0) { continue }
        Test-VxCancel
        $before = @(Get-VxBackupIds)
        try {
            switch ($kind) {
                'startup' {
                    foreach ($it in $items) {
                        Test-VxCancel
                        try {
                            $null = Invoke-VxStartupSetJob @{ id = [string]$it.id; enabled = ([string]$it.op -eq 'on') }
                            [void]$results.Add((New-VxPlanExtraOutcome $it $true '' ''))
                        } catch {
                            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                            [void]$results.Add((New-VxPlanExtraOutcome $it $false (Get-VxErrorText $_) ''))
                        }
                    }
                }
                'netcfg' {
                    $p = @{ label = $Label; tweaks = @(); revertTweaks = @() }
                    foreach ($it in $items) {
                        switch ([string]$it.id) {
                            'autotuning' { $p['autotuning'] = $true }
                            'flushdns' { $p['flushDns'] = $true }
                            'dns' { $p['dns'] = @{ servers = @($it.value.servers); adapters = $it.value.adapters } }
                            'mtu' { $p['mtu'] = @{ guid = [string]$it.value.guid; mtu = [int]$it.value.mtu } }
                            'qos' { $p['qos'] = @{ exe = [string]$it.value.exe; dscp = [int]$it.value.dscp } }
                            'qos-remove' { $p['qosRemove'] = [string]$it.value.name }
                        }
                    }
                    try {
                        $r = Invoke-VxNetApplyJob $p
                        $failedBy = @{}
                        foreach ($x in @($r.results)) { if (-not $x.ok) { $failedBy[[string]$x.id] = [string]$x.error } }
                        foreach ($it in $items) {
                            $err = ''
                            foreach ($k in @($failedBy.Keys)) { if ($k -eq [string]$it.id -or ($k -like 'dns:*' -and [string]$it.id -eq 'dns')) { $err = [string]$failedBy[$k] } }
                            [void]$results.Add((New-VxPlanExtraOutcome $it ([string]::IsNullOrEmpty($err)) $err ''))
                        }
                    } catch {
                        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                        foreach ($it in $items) { [void]$results.Add((New-VxPlanExtraOutcome $it $false (Get-VxErrorText $_) '')) }
                    }
                }
                'gameboost' {
                    foreach ($it in $items) {
                        Test-VxCancel
                        try {
                            $E = Get-VxPlanGame ([string]$it.id)
                            if ($null -eq $E) { throw 'Dieses Spiel kennt VELOX nicht mehr.' }
                            $null = Invoke-VxGameBoostJob @{ path = [string]$E.path; name = [string]$E.name; source = [string](Get-VxProp $E 'source' 'manual'); priority = [bool]$it.priority; gpu = [bool]$it.gpu; fso = [bool]$it.fso }
                            [void]$results.Add((New-VxPlanExtraOutcome $it $true '' ''))
                        } catch {
                            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                            [void]$results.Add((New-VxPlanExtraOutcome $it $false (Get-VxErrorText $_) ''))
                        }
                    }
                }
                'gamecfg' {
                    foreach ($it in $items) {
                        Test-VxCancel
                        try {
                            $p = @{ id = [string]$it.id; level = [string]$it.level }
                            if ($null -ne (Get-VxProp $it 'effects')) { $p['effects'] = $it.effects }
                            $r = Invoke-VxGameProfileApplyJob $p
                            $bad = @(@(Get-VxProp $r 'failed' @()))
                            $err = ''
                            if ($bad.Count -gt 0) { $err = [string](Get-VxProp $bad[0] 'error' 'Nicht alles ging.') }
                            [void]$results.Add((New-VxPlanExtraOutcome $it ($bad.Count -eq 0) $err ''))
                        } catch {
                            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                            [void]$results.Add((New-VxPlanExtraOutcome $it $false (Get-VxErrorText $_) ''))
                        }
                    }
                }
                'maintask' {
                    try {
                        $run = Invoke-VxMaintRun @($items | ForEach-Object { [string]$_.id }) 'manual'
                        foreach ($it in $items) {
                            $x = @(@($run.items) | Where-Object { [string]$_.id -eq [string]$it.id })[0]
                            $st = [string](Get-VxProp $x 'status' 'ok')
                            [void]$results.Add((New-VxPlanExtraOutcome $it ($st -ne 'failed') $(if ($st -eq 'failed') { [string](Get-VxProp $x 'summary' '') } else { '' }) ([string](Get-VxProp $x 'summary' ''))))
                        }
                    } catch {
                        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                        foreach ($it in $items) { [void]$results.Add((New-VxPlanExtraOutcome $it $false (Get-VxErrorText $_) '')) }
                    }
                }
            }
        } finally {
            foreach ($j in @(Get-VxPlanNewJournals $before)) { [void]$journals.Add([string]$j) }
        }
    }
    return [ordered]@{ results = $results.ToArray(); journals = $journals.ToArray() }
}

# ------------------------------------------------------------------ measuring step (autopilot)

# One reading of the PC-Score (read-only): the same signals as the score page, so before / after are comparable.
function Get-VxPlanMeasureSnapshot {
    try {
        $c = Get-VxScoreCompute
        $cov = @($c.components | Where-Object { [string]$_.id -eq 'coverage' })[0]
        $applied = 0; $total = 0
        if ($null -ne $cov) { $applied = [int](Get-VxProp $cov.facts 'applied' 0); $total = [int](Get-VxProp $cov.facts 'total' 0) }
        return [ordered]@{ score = $c.score; measured = [int]$c.measured; confidence = [string]$c.confidence; applied = $applied; total = $total }
    } catch { return $null }
}
