# VELOX - core/BiosVendor.ps1
# BIOS-Automatik, Teil 1: BIOS-Einstellungen LESEN und - nur wo der Hersteller eine offizielle
# Windows-Schnittstelle anbietet - SETZEN.
#
#   Dell    DCIM-WMI (root\dcim\sysman, Dell Command | Monitor) oder Dell Command | Configure (cctk.exe)
#   HP      HP_BIOSSettingInterface (root\HP\InstrumentedBIOS)
#   Lenovo  Lenovo_SetBiosSetting + Lenovo_SaveBiosSettings (root\wmi)
#   ASUS / MSI / Gigabyte / ASRock (Mainboards): es gibt keine offizielle Schnittstelle -> nur lesen.
#
# Ehrliche Regeln (alle von tests/Bios.Tests... geprueft):
#  * Es wird nur geschrieben, was in data/bios/vendor-settings.json als Ziel (goal) steht UND in der
#    Liste steht, die der PC selbst meldet. Nie Passwoerter, Boot-Reihenfolge/-Modus, TPM loeschen,
#    Werkseinstellungen, Spannungen oder Takte (neverTouch).
#  * Ein BIOS-Passwort wird erfragt und nur fuer den einen Aufruf im Speicher gehalten - nie in Journal,
#    Logs, Ergebnis, Cache oder Einstellungen.
#  * Jede Aenderung wird vorher ins Journal geschrieben (op "biosset", vorheriger Wert), ist per Job
#    "bios-settings-revert" (oder Verlauf, sobald Engine.ps1 den Eintrag kennt: Restore-VxBiosSetEntry,
#    Get-VxBiosSetLabel, Test-VxBiosSetEntryAllowed) rueckgaengig zu machen und wirkt erst nach dem Neustart.
#  * Nach dem Neustart prueft "bios-recheck" (core/BiosVendorLedger.ps1), was jetzt wirklich gilt.
#
# Jobs: bios-settings { } (lesen, Plan), bios-settings-apply { goals, password?, suspendBitLocker?, confirm },
#       bios-settings-revert { backupId, password? }.
# Nur Funktionsdefinitionen.

# ------------------------------------------------------------------ data

function Get-VxBiosVendorDataFile {
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.DataDir, 'bios'), 'vendor-settings.json')
    if (-not [IO.File]::Exists($f)) {
        $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.AppRoot, 'data'), 'bios'), 'vendor-settings.json')
    }
    return $f
}

function Import-VxBiosVendorData {
    $ctx = $global:VxCtx
    if ($ctx.Cache.ContainsKey('biosVendorData')) { return $ctx.Cache['biosVendorData'] }
    $f = Get-VxBiosVendorDataFile
    if (-not [IO.File]::Exists($f)) { throw 'Die BIOS-Einstellungsdaten (data\bios\vendor-settings.json) fehlen.' }
    $d = Read-VxJsonFile $f
    $ctx.Cache['biosVendorData'] = $d
    return $d
}

# Structural check of vendor-settings.json (used by the tests). Returns German problem lines.
function Get-VxBiosVendorDataProblems($Data) {
    $out = New-Object System.Collections.Generic.List[string]
    $items = @{}
    foreach ($it in @((Import-VxBiosData).items)) { $items[[string]$it.id] = $true }
    foreach ($v in @('dell', 'hp', 'lenovo')) {
        $vd = Get-VxProp (Get-VxProp $Data 'vendors') $v
        if ($null -eq $vd) { $out.Add("Hersteller '$v' fehlt."); continue }
        foreach ($k in @('name', 'match', 'interfaces', 'installHint', 'docs')) { if (-not (Test-VxProp $vd $k)) { $out.Add("Hersteller '$v': '$k' fehlt.") } }
    }
    foreach ($v in @('asus', 'msi', 'gigabyte', 'asrock', 'generic')) { if (-not (Test-VxProp (Get-VxProp $Data 'readOnly') $v)) { $out.Add("readOnly '$v' fehlt.") } }
    $ids = @{}
    foreach ($g in @($Data.goals)) {
        $id = [string]$g.id
        if ($ids.ContainsKey($id)) { $out.Add("Ziel '$id' steht zweimal da.") }
        $ids[$id] = $true
        if (-not $items.ContainsKey([string]$g.item)) { $out.Add("Ziel '$id': Punkt '$($g.item)' gibt es in recommendations.json nicht.") }
        foreach ($k in @('title', 'why', 'risk', 'bitlocker', 'when', 'names', 'on', 'verify', 'doneText')) { if (-not (Test-VxProp $g $k)) { $out.Add("Ziel '$id': '$k' fehlt.") } }
        if (@('safe', 'moderate') -notcontains [string]$g.risk) { $out.Add("Ziel '$id': Risiko muss safe oder moderate sein.") }
        foreach ($w in @($g.when)) { if (-not (Test-VxProp $w 'fact') -or -not (Test-VxProp $w 'is')) { $out.Add("Ziel '$id': when braucht fact + is.") } }
        foreach ($v in @('dell', 'hp', 'lenovo')) {
            foreach ($rx in @(Get-VxProp (Get-VxProp $g 'names') $v @())) {
                try { $null = [regex]::new([string]$rx) } catch { $out.Add("Ziel '$id': Muster '$rx' ist kein gültiger regulärer Ausdruck.") }
                foreach ($nt in @($Data.neverTouch)) {
                    # a goal's exact documented name must never be caught by the neverTouch list
                    foreach ($doc in @(Get-VxProp (Get-VxProp $g 'documented') $v @())) { if ([regex]::IsMatch([string]$doc, [string]$nt)) { $out.Add("Ziel '$id': '$doc' steht auf der Nie-anfassen-Liste.") } }
                }
            }
        }
        foreach ($val in @($g.on)) {
            foreach ($nt in @($Data.neverTouch)) { if ([regex]::IsMatch([string]$val, [string]$nt)) { $out.Add("Ziel '$id': Wert '$val' steht auf der Nie-anfassen-Liste.") } }
        }
    }
    foreach ($nt in @($Data.neverTouch)) { try { $null = [regex]::new([string]$nt) } catch { $out.Add("neverTouch '$nt' ist kein gültiger Ausdruck.") } }
    return $out.ToArray()
}

# ------------------------------------------------------------------ who is the vendor

# 'dell' | 'hp' | 'lenovo' (complete PCs / laptops: the BIOS maker offers a Windows interface) or the board
# vendor 'asus' | 'msi' | 'gigabyte' | 'asrock' | 'generic' (read-only).
function Get-VxBiosOemVendor($Raw) {
    $data = Import-VxBiosVendorData
    $cs = Get-VxProp $Raw 'computerSystem'
    $bb = Get-VxProp $Raw 'baseBoard'
    $bi = Get-VxProp $Raw 'bios'
    $texts = @([string](Get-VxProp $cs 'Manufacturer' ''), [string](Get-VxProp $bb 'Manufacturer' ''), [string](Get-VxProp $bi 'Manufacturer' ''), [string](Get-VxProp $cs 'Model' ''))
    foreach ($v in @('dell', 'hp', 'lenovo')) {
        $rx = [string](Get-VxProp (Get-VxProp (Get-VxProp $data 'vendors') $v) 'match' '')
        if (-not $rx) { continue }
        # manufacturer fields first (a model name alone is not proof), model only as a tie-break for "Alienware" etc.
        foreach ($t in @($texts[0], $texts[1], $texts[2])) { if ($t -and [regex]::IsMatch($t, $rx)) { return $v } }
    }
    $bv = Get-VxBoardVendor ($texts[1] + ' ' + $texts[0])
    return $bv
}

# ------------------------------------------------------------------ simulated PC (tests + Testmodus)

function Get-VxBiosAutoFixtureFile {
    $ctx = $global:VxCtx
    $name = ''
    if ($ctx.ContainsKey('BiosAutoFixture') -and $ctx.BiosAutoFixture) { $name = [string]$ctx.BiosAutoFixture }
    elseif ($ctx.Simulate -and $env:VELOX_BIOSAUTO_FIXTURE) { $name = [string]$env:VELOX_BIOSAUTO_FIXTURE }
    if (-not $name) { return $null }
    if ($name -match '[\\/]' -or $name.EndsWith('.json')) { return $name }
    return [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'tests'), 'fixtures'), 'biosauto') + [IO.Path]::DirectorySeparatorChar + $name + '.json'
}

# The mutable simulated vendor interface, or $null when this run has none. Lives in $ctx.Sim.
function Get-VxBiosSimAuto {
    $ctx = $global:VxCtx
    if ($ctx.Sim.ContainsKey('biosAuto') -and $null -ne $ctx.Sim['biosAuto']) { return $ctx.Sim['biosAuto'] }
    $f = Get-VxBiosAutoFixtureFile
    if (-not $f) { return $null }
    if (-not [IO.File]::Exists($f)) { throw ('BIOS-Automatik-Testdaten nicht gefunden: ' + $f) }
    $fx = ConvertTo-VxHashtable (Read-VxJsonFile $f)
    $attrs = [ordered]@{}
    foreach ($a in @($fx.attributes)) {
        $attrs[[string]$a.name] = @{ name = [string]$a.name; current = [string]$a.current; possible = @(@($a.possible) | ForEach-Object { [string]$_ }); readOnly = [bool](Get-VxProp $a 'readOnly' $false); pending = $null; reject = [bool](Get-VxProp $a 'reject' $false) }
    }
    $st = @{
        fixture = [IO.Path]::GetFileNameWithoutExtension($f); bios = [string](Get-VxProp $fx 'bios' ''); vendor = [string]$fx.vendor
        interface = [string](Get-VxProp $fx 'interface' ''); available = [bool](Get-VxProp $fx 'available' $true)
        passwordSet = [bool](Get-VxProp $fx 'passwordSet' $false); password = [string](Get-VxProp $fx 'password' '')
        lastBoot = [string](Get-VxProp $fx 'lastBoot' '2026-10-30T08:00:00'); attrs = $attrs
        calls = (New-Object System.Collections.ArrayList); overlay = @{}; bootNo = 1; update = $null; updateStaged = $null; updateApplied = $null
    }
    if (Test-VxProp $fx 'update') { $st['update'] = $fx['update'] }
    $ctx.Sim['biosAuto'] = $st
    return $st
}

# Names of the BIOS fixture PC a BiosAuto fixture belongs to (Get-VxBiosFixtureFile asks for it).
function Get-VxBiosAutoFixtureBios {
    $f = Get-VxBiosAutoFixtureFile
    if (-not $f -or -not [IO.File]::Exists($f)) { return '' }
    try { return [string](Get-VxProp (Read-VxJsonFile $f) 'bios' '') } catch { return '' }
}

# ------------------------------------------------------------------ the interface of this PC

# @{ vendor; id; name; available; reason; sim } - id: dcim-wmi | cctk | hp-wmi | lenovo-wmi | sim
function Get-VxBiosVendorIface([string]$Vendor) {
    $ctx = $global:VxCtx
    $data = Import-VxBiosVendorData
    $vd = Get-VxProp (Get-VxProp $data 'vendors') $Vendor
    $o = [ordered]@{ vendor = $Vendor; id = ''; name = ''; available = $false; reason = ''; sim = $false; cctk = '' }
    if ($null -eq $vd) { $o.reason = 'Für diesen Hersteller gibt es keine offizielle Windows-Schnittstelle.'; return $o }
    $sim = Get-VxBiosSimAuto
    if ($null -ne $sim) {
        $o.sim = $true; $o.id = [string]$sim.interface; $o.available = [bool]$sim.available
        $o.name = [string](Get-VxProp (Get-VxProp $vd 'interfaceNames') ([string]$sim.interface) ([string]$vd.name))
        if (-not $o.available) { $o.reason = [string]$vd.installHint }
        return $o
    }
    if ($ctx.Simulate -or -not $ctx.Windows) { $o.reason = 'Im Testmodus gibt es keine Herstellerschnittstelle.'; return $o }
    $names = Get-VxProp $vd 'interfaceNames'
    switch ($Vendor) {
        'dell' {
            $ok = $false
            try { $null = @(Get-CimInstance -Namespace 'root/dcim/sysman' -ClassName 'DCIM_BIOSService' -OperationTimeoutSec 10 -ErrorAction Stop); $ok = $true } catch { $ok = $false }
            if ($ok) { $o.id = 'dcim-wmi'; $o.available = $true }
            else {
                $cc = Find-VxDellCctk
                if ($cc) { $o.id = 'cctk'; $o.available = $true; $o.cctk = $cc }
            }
        }
        'hp' {
            try { $null = @(Get-CimInstance -Namespace 'root/HP/InstrumentedBIOS' -ClassName 'HP_BIOSSettingInterface' -OperationTimeoutSec 10 -ErrorAction Stop); $o.id = 'hp-wmi'; $o.available = $true } catch { $o.available = $false }
        }
        'lenovo' {
            try { $null = @(Get-CimInstance -Namespace 'root/wmi' -ClassName 'Lenovo_SetBiosSetting' -OperationTimeoutSec 10 -ErrorAction Stop); $o.id = 'lenovo-wmi'; $o.available = $true } catch { $o.available = $false }
        }
    }
    if ($o.available) { $o.name = [string](Get-VxProp $names $o.id $o.id) }
    else { $o.reason = [string]$vd.installHint }
    return $o
}

function Find-VxDellCctk {
    $vd = Get-VxProp (Get-VxProp (Import-VxBiosVendorData) 'vendors') 'dell'
    foreach ($p in @($vd.cctkPaths)) {
        $x = [Environment]::ExpandEnvironmentVariables([string]$p)
        try { if ([IO.File]::Exists($x)) { return $x } } catch { $null = $_ }
    }
    return ''
}

# ------------------------------------------------------------------ read what the PC reports

# One attribute: @{ name; current; possible[]; readOnly; pending; possibleKnown }
function New-VxBiosAttr([string]$Name, [string]$Current, $Possible, [bool]$ReadOnly, $Pending = $null, [bool]$PossibleKnown = $true) {
    return @{ name = $Name; current = $Current; possible = @(@($Possible) | Where-Object { $null -ne $_ -and [string]$_ -ne '' } | ForEach-Object { [string]$_ }); readOnly = $ReadOnly; pending = $Pending; possibleKnown = $PossibleKnown }
}

function Get-VxFirstString($Value) {
    foreach ($x in @($Value)) { if ($null -ne $x -and [string]$x -ne '') { return [string]$x } }
    return ''
}

# Everything the BIOS of this PC reports through the vendor interface (cctk: only the documented names).
function Get-VxBiosVendorAttrs($Iface, $Data) {
    $out = New-Object System.Collections.ArrayList
    if ($Iface.sim) {
        $sim = Get-VxBiosSimAuto
        foreach ($k in @($sim.attrs.Keys)) {
            $a = $sim.attrs[$k]
            [void]$out.Add((New-VxBiosAttr $a.name $a.current $a.possible $a.readOnly $a.pending))
        }
        return $out.ToArray()
    }
    switch ([string]$Iface.id) {
        'dcim-wmi' {
            foreach ($r in @(Get-CimInstance -Namespace 'root/dcim/sysman' -ClassName 'DCIM_BIOSEnumeration' -OperationTimeoutSec 20 -ErrorAction Stop)) {
                $pend = Get-VxFirstString (Get-VxProp $r 'PendingValue' $null)
                $pv = $null; if ($pend) { $pv = $pend }
                [void]$out.Add((New-VxBiosAttr ([string]$r.AttributeName) (Get-VxFirstString $r.CurrentValue) @($r.PossibleValues) ([bool](Get-VxProp $r 'IsReadOnly' $false)) $pv))
            }
        }
        'hp-wmi' {
            foreach ($r in @(Get-CimInstance -Namespace 'root/HP/InstrumentedBIOS' -ClassName 'HP_BIOSEnumeration' -OperationTimeoutSec 20 -ErrorAction Stop)) {
                $cur = [string](Get-VxProp $r 'CurrentValue' '')
                if (-not $cur) { $cur = [string](Get-VxProp $r 'Value' '') }
                [void]$out.Add((New-VxBiosAttr ([string]$r.Name) ($cur -replace '^\*', '') @($r.PossibleValues) ([bool](Get-VxProp $r 'IsReadOnly' $false))))
            }
        }
        'lenovo-wmi' {
            foreach ($r in @(Get-CimInstance -Namespace 'root/wmi' -ClassName 'Lenovo_BiosSetting' -OperationTimeoutSec 20 -ErrorAction Stop)) {
                $cs = [string](Get-VxProp $r 'CurrentSetting' '')
                $m = [regex]::Match($cs, '^(?<n>[^,;]+),(?<v>[^;]*)(?:;\s*\[Optional:(?<o>[^\]]*)\])?')
                if (-not $m.Success) { continue }
                $poss = @(); if ($m.Groups['o'].Success) { $poss = @($m.Groups['o'].Value -split ',' | ForEach-Object { $_.Trim() }) }
                [void]$out.Add((New-VxBiosAttr $m.Groups['n'].Value.Trim() $m.Groups['v'].Value.Trim() $poss $false $null ($poss.Count -gt 0)))
            }
        }
        'cctk' {
            $seen = @{}
            foreach ($g in @($Data.goals)) {
                foreach ($n in @(Get-VxProp (Get-VxProp $g 'documented') 'dell' @())) {
                    if ($seen.ContainsKey([string]$n)) { continue }
                    $seen[[string]$n] = $true
                    $r = Invoke-VxNative -FilePath ([string]$Iface.cctk) -Arguments @(('--' + [string]$n)) -TimeoutSec 20
                    if ($r.ExitCode -ne 0) { continue }
                    $m = [regex]::Match([string]$r.Output, '(?m)^\s*' + [regex]::Escape([string]$n) + '\s*=\s*(.+?)\s*$', 'IgnoreCase')
                    if ($m.Success) { [void]$out.Add((New-VxBiosAttr ([string]$n) $m.Groups[1].Value @() $false $null $false)) }
                }
            }
        }
    }
    return $out.ToArray()
}

# Lenovo lists the allowed values separately (older BIOS builds).
function Get-VxBiosVendorPossible($Iface, [string]$Name) {
    if ([string]$Iface.id -ne 'lenovo-wmi' -or $Iface.sim) { return @() }
    try {
        $r = (Get-WmiObject -Namespace 'root\wmi' -Class 'Lenovo_GetBiosSelections' -ErrorAction Stop).GetBiosSelections($Name)
        return @(([string]$r.Selections) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    } catch { return @() }
}

# $true / $false, or $null when the interface does not say.
function Get-VxBiosVendorPasswordSet($Iface) {
    if ($Iface.sim) { return [bool](Get-VxBiosSimAuto).passwordSet }
    try {
        switch ([string]$Iface.id) {
            'dcim-wmi' {
                foreach ($r in @(Get-CimInstance -Namespace 'root/dcim/sysman' -ClassName 'DCIM_BIOSPassword' -OperationTimeoutSec 15 -ErrorAction Stop)) {
                    if ([string]$r.AttributeName -match '(?i)admin|setup|system') { if ([bool]$r.IsSet) { return $true } }
                }
                return $false
            }
            'hp-wmi' {
                $r = @(Get-CimInstance -Namespace 'root/HP/InstrumentedBIOS' -ClassName 'HP_BIOSPassword' -Filter "Name='Setup Password'" -OperationTimeoutSec 15 -ErrorAction Stop)
                if ($r.Count -eq 0) { return $null }
                return [bool]$r[0].IsSet
            }
            'lenovo-wmi' {
                $r = @(Get-CimInstance -Namespace 'root/wmi' -ClassName 'Lenovo_BiosPasswordSettings' -OperationTimeoutSec 15 -ErrorAction Stop)
                if ($r.Count -eq 0) { return $null }
                return (([int]$r[0].PasswordState -band 2) -ne 0)
            }
        }
    } catch { $null = $_ }
    return $null
}

# ------------------------------------------------------------------ write

function Test-VxBiosNeverTouch([string]$Name, $Data) {
    foreach ($rx in @($Data.neverTouch)) { if ([regex]::IsMatch($Name, [string]$rx)) { return $true } }
    return $false
}

function Get-VxHpReturnText([int]$Code) {
    switch ($Code) {
        0 { return 'ok' } 1 { return 'Wird von diesem BIOS nicht unterstützt.' } 2 { return 'Unbekannter Fehler im BIOS.' } 3 { return 'Zeitüberschreitung im BIOS.' }
        4 { return 'Das BIOS hat die Änderung abgelehnt.' } 5 { return 'Wert oder Name nicht erlaubt.' } 6 { return 'Zugriff verweigert – vermutlich fehlt das BIOS-Passwort oder es ist falsch.' }
    }
    return ('Das BIOS meldet Code ' + $Code + '.')
}

# One write through the vendor interface. The password lives only in this call. Returns
# @{ ok; message; code }. NEVER pass anything else than a name/value resolved from the goals.
function Set-VxBiosVendorAttr($Iface, [string]$Name, [string]$Value, [string]$Password = '') {
    $res = @{ ok = $false; message = ''; code = $null }
    if ($Iface.sim) {
        $sim = Get-VxBiosSimAuto
        [void]$sim.calls.Add(('set ' + $Name + '=' + $Value + $(if ($Password) { ' (mit Passwort)' } else { '' })))
        if (-not $sim.attrs.Contains($Name)) { $res.message = 'Dieses BIOS kennt die Einstellung nicht.'; $res.code = 5; return $res }
        $a = $sim.attrs[$Name]
        if ($sim.passwordSet -and $Password -ne [string]$sim.password) { $res.message = 'Zugriff verweigert – das BIOS-Passwort fehlt oder ist falsch.'; $res.code = 6; return $res }
        if ($a.readOnly -or $a.reject) { $res.message = 'Das BIOS hat die Änderung abgelehnt.'; $res.code = 4; return $res }
        if (@($a.possible) -notcontains $Value) { $res.message = 'Wert nicht erlaubt.'; $res.code = 5; return $res }
        $a.pending = $Value
        $res.ok = $true; $res.code = 0
        return $res
    }
    try {
        switch ([string]$Iface.id) {
            'dcim-wmi' {
                $svc = @(Get-WmiObject -Namespace 'root/dcim/sysman' -Class 'DCIM_BIOSService' -ErrorAction Stop)[0]
                $pw = $null; if ($Password) { $pw = $Password }
                $r = $svc.SetBIOSAttributes($null, $null, $Name, $Value, $pw)
                $code = $null
                try { $code = [int]$r.SetResult } catch { $code = $null }
                if ($null -eq $code) { try { $code = [int]$r.ReturnValue } catch { $code = $null } }
                $res.code = $code
                # the return codes differ between Dell builds: the read-back below decides
                $res.ok = ($null -eq $code -or $code -eq 0)
                if (-not $res.ok) { $res.message = ('Dell meldet Code {0}.' -f $code) }
            }
            'cctk' {
                $args2 = @(('--' + $Name + '=' + $Value))
                if ($Password) { $args2 += ('--valsetuppwd=' + $Password) }
                $r = Invoke-VxNative -FilePath ([string]$Iface.cctk) -Arguments $args2 -TimeoutSec 30
                $res.code = $r.ExitCode
                $res.ok = ($r.ExitCode -eq 0)
                if (-not $res.ok) {
                    $t = (([string]$r.Output + ' ' + [string]$r.Error).Trim())
                    if ($Password) { $t = $t.Replace($Password, '***') }
                    if ($t.Length -gt 200) { $t = $t.Substring(0, 200) }
                    $res.message = 'Dell Command | Configure meldet: ' + $t
                }
            }
            'hp-wmi' {
                $pw = '<utf-16/>' + $Password
                $r = Invoke-CimMethod -Namespace 'root/HP/InstrumentedBIOS' -ClassName 'HP_BIOSSettingInterface' -MethodName 'SetBIOSSetting' -Arguments @{ Name = $Name; Value = $Value; Password = $pw } -ErrorAction Stop
                $res.code = [int]$r.Return
                $res.ok = ($res.code -eq 0)
                if (-not $res.ok) { $res.message = Get-VxHpReturnText $res.code }
            }
            'lenovo-wmi' {
                # the documented call style of Lenovo's WMI guide: set, (password), save
                $r1 = (Get-WmiObject -Namespace 'root\wmi' -Class 'Lenovo_SetBiosSetting' -ErrorAction Stop).SetBiosSetting($Name + ',' + $Value)
                $s1 = [string]$r1.return
                if ($s1 -ne 'Success') { $res.message = 'Das BIOS meldet: ' + $s1; return $res }
                if ($Password) {
                    $r2 = (Get-WmiObject -Namespace 'root\wmi' -Class 'Lenovo_WmiOpcodeInterface' -ErrorAction Stop).WmiOpcodeInterface('WmiOpcodePasswordAdmin:' + $Password)
                    if ([string]$r2.return -ne 'Success') { $res.message = 'Das BIOS hat das Passwort nicht angenommen.'; return $res }
                }
                $r3 = (Get-WmiObject -Namespace 'root\wmi' -Class 'Lenovo_SaveBiosSettings' -ErrorAction Stop).SaveBiosSettings()
                $s3 = [string]$r3.return
                $res.ok = ($s3 -eq 'Success')
                if (-not $res.ok) { $res.message = 'Das BIOS konnte die Änderung nicht speichern: ' + $s3 }
            }
            default { $res.message = 'Keine Schnittstelle.' }
        }
    } catch {
        $m = [string]$_.Exception.Message
        if ($Password) { $m = $m.Replace($Password, '***') }
        $res.ok = $false
        $res.message = 'Die Herstellerschnittstelle hat einen Fehler gemeldet: ' + $m
    }
    return $res
}

# ------------------------------------------------------------------ plan: which goals fit this PC

function Test-VxBiosGoalWhen($Goal, $Facts) {
    foreach ($w in @($Goal.when)) {
        $v = [string](Get-VxBiosFact $Facts ([string]$w.fact))
        if ($v -ne [string]$w.is) { return $false }
    }
    return $true
}

function Get-VxBiosGoalDoneText([string]$GoalId, $Facts) {
    switch ($GoalId) {
        'ram-profile' {
            $label = 'RAM-Profil'
            if ([string]$Facts.cpu.vendor -eq 'intel') { $label = 'XMP' }
            elseif ([string]$Facts.cpu.vendor -eq 'amd') { if ([string]$Facts.ram.type -eq 'DDR5') { $label = 'EXPO' } else { $label = 'XMP/D.O.C.P.' } }
            return ('{0} aktiv: {1} MT/s' -f $label, [int]$Facts.ram.configuredMHz)
        }
        'secure-boot' { return 'Secure Boot ist an.' }
        'tpm' { if ($Facts.tpm.version) { return ('TPM {0} ist an.' -f $Facts.tpm.version) }; return 'TPM ist an.' }
        'virtualization' { return 'Virtualisierung ist an.' }
        'rebar' { if ($null -ne $Facts.gpu.bar1MiB) { return ('Resizable BAR ist an ({0} MiB BAR1).' -f $Facts.gpu.bar1MiB) }; return 'Resizable BAR ist an.' }
        'uefi-csm' { return 'CSM ist aus – Windows startet im reinen UEFI-Modus.' }
    }
    return ''
}

# The whole picture for the BIOS page: vendor, interface, password, and per goal what VELOX could set.
function Get-VxBiosSettingsPlan($Facts, $Raw, $Data) {
    $vdata = Import-VxBiosVendorData
    $vendor = Get-VxBiosOemVendor $Raw
    $writableVendor = (@('dell', 'hp', 'lenovo') -contains $vendor)
    $plan = [ordered]@{
        vendor = $vendor; vendorName = ''; writable = $false; interface = $null; passwordSet = $null
        readOnlyText = ''; unavailableReason = ''; installUrl = ''; docs = @(); goals = @(); appliesOn = ''
    }
    $iface = $null
    $attrs = @()
    if ($writableVendor) {
        $vd = Get-VxProp $vdata.vendors $vendor
        $plan.vendorName = [string]$vd.name; $plan.installUrl = [string]$vd.installUrl; $plan.docs = @($vd.docs); $plan.appliesOn = [string]$vd.appliesOn
        $iface = Get-VxBiosVendorIface $vendor
        $plan.interface = [ordered]@{ id = $iface.id; name = $iface.name; available = $iface.available; simulated = $iface.sim }
        if ($iface.available) {
            $plan.writable = $true
            try { $attrs = @(Get-VxBiosVendorAttrs $iface $vdata) } catch { $plan.writable = $false; $plan.unavailableReason = 'Die Einstellungen des BIOS ließen sich nicht lesen: ' + $_.Exception.Message; Write-VxFileLog 'warn' ('BIOS-Automatik: ' + $_.Exception.Message) }
            if ($plan.writable) { $plan.passwordSet = Get-VxBiosVendorPasswordSet $iface }
        } else { $plan.unavailableReason = [string]$iface.reason }
    } else {
        $ro = Get-VxProp $vdata.readOnly $vendor
        if ($null -eq $ro) { $ro = $vdata.readOnly.generic }
        $plan.vendorName = [string]$ro.name; $plan.readOnlyText = [string]$ro.text
    }
    $goals = New-Object System.Collections.ArrayList
    # one source of truth: a goal only shows when the BIOS-Check itself lists its item for this PC
    $hiddenItems = @{}
    foreach ($h in @((Get-VxBiosReport $Facts $Data).hidden)) { $hiddenItems[[string]$h.id] = $true }
    foreach ($g in @($vdata.goals)) {
        if ($hiddenItems.ContainsKey([string]$g.item)) { continue }
        if (-not (Test-VxBiosGoalWhen $g $Facts)) { continue }
        $e = [ordered]@{
            id = [string]$g.id; item = [string]$g.item; code = [string]$g.code; title = [string]$g.title; why = [string]$g.why; risk = [string]$g.risk; warn = [string]$g.warn
            bitlocker = [string]$g.bitlocker; canApply = $false; reason = ''; attribute = $null; documented = $false; doneText = [string]$g.doneText
        }
        if (-not $writableVendor) { $e.reason = 'Hier musst du selbst ins BIOS (VELOX führt dich hin).'; [void]$goals.Add($e); continue }
        if (-not $plan.writable) { $e.reason = $(if ($plan.unavailableReason) { [string]$plan.unavailableReason } else { 'Die Herstellerschnittstelle ist nicht verfügbar.' }); [void]$goals.Add($e); continue }
        $rxs = @(Get-VxProp $g.names $vendor @())
        $hit = $null
        foreach ($a in $attrs) {
            if (Test-VxBiosNeverTouch ([string]$a.name) $vdata) { continue }
            foreach ($rx in $rxs) { if ([regex]::IsMatch([string]$a.name, [string]$rx)) { $hit = $a; break } }
            if ($null -ne $hit) { break }
        }
        if ($null -eq $hit) { $e.reason = 'Dein BIOS meldet diese Einstellung nicht über die Herstellerschnittstelle – bitte selbst im BIOS einstellen.'; [void]$goals.Add($e); continue }
        $poss = @($hit.possible)
        if ($poss.Count -eq 0 -and $hit.possibleKnown) { $poss = @(Get-VxBiosVendorPossible $iface ([string]$hit.name)) }
        $target = $null
        if ($poss.Count -gt 0) {
            foreach ($cand in @($g.on)) {
                $m = @($poss | Where-Object { [string]::Equals([string]$_, [string]$cand, [StringComparison]::OrdinalIgnoreCase) })
                if ($m.Count -gt 0) { $target = [string]$m[0]; break }
            }
        } elseif (-not $hit.possibleKnown) { $target = [string]@($g.on)[0] }
        $doc = @(Get-VxProp (Get-VxProp $g 'documented') $vendor @())
        $e.documented = ($doc -contains [string]$hit.name)
        $e.attribute = [ordered]@{ name = [string]$hit.name; current = [string]$hit.current; target = $target; possible = $poss }
        if ($hit.readOnly) { $e.reason = 'Diese Einstellung ist im BIOS schreibgeschützt (oft hängt sie von einer anderen ab).' }
        elseif ($null -eq $target) { $e.reason = 'Dein BIOS bietet keinen passenden Wert an – bitte selbst im BIOS einstellen.' }
        elseif ([string]::Equals([string]$hit.current, $target, [StringComparison]::OrdinalIgnoreCase)) { $e.reason = 'Im BIOS steht der Wert schon richtig – Windows übernimmt ihn eventuell erst nach einem Neustart.' }
        elseif ($null -ne $hit.pending -and [string]::Equals([string]$hit.pending, $target, [StringComparison]::OrdinalIgnoreCase)) { $e.reason = 'Ist schon vorgemerkt und wird beim nächsten Neustart wirksam.' }
        else { $e.canApply = $true }
        [void]$goals.Add($e)
    }
    $plan.goals = $goals.ToArray()
    return $plan
}

# ------------------------------------------------------------------ job: bios-settings (read)

function Invoke-VxBiosSettingsJob($Params) {
    Set-VxProgress 0.05 'Lese BIOS und Mainboard ...'
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    Test-VxCancel
    Set-VxProgress 0.4 'Frage die Herstellerschnittstelle ...'
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $plan = Get-VxBiosSettingsPlan $facts $raw $data
    $pending = Get-VxBiosPendingSummary
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ plan = $plan; pending = $pending; scanned = (Get-VxNowIso) }
}

# ------------------------------------------------------------------ journal ops "biosset"

# Engine.ps1 asks these three (one line each in Restore-VxEntry, Get-VxEntryLabel, restore allow-list).
function Get-VxBiosSetLabel($E) {
    return ('BIOS-Einstellung ' + [string](Get-VxProp $E 'name' ''))
}

function Test-VxBiosSetEntryAllowed($E) {
    $no = 'Dieser BIOS-Eintrag ist nicht erlaubt.'
    $data = Import-VxBiosVendorData
    $vendor = [string](Get-VxProp $E 'vendor' '')
    if (@('dell', 'hp', 'lenovo') -notcontains $vendor) { return $no }
    $name = [string](Get-VxProp $E 'name' '')
    if (-not $name -or (Test-VxBiosNeverTouch $name $data)) { return $no }
    # only a name that one of the goals can name for this vendor
    $ok = $false
    foreach ($g in @($data.goals)) { foreach ($rx in @(Get-VxProp $g.names $vendor @())) { if ([regex]::IsMatch($name, [string]$rx)) { $ok = $true } } }
    if (-not $ok) { return $no }
    return $null
}

# Puts the previous value back (journal replay and the revert job). A BIOS password is never kept:
# with one set, this asks for it (the revert job takes it as a parameter, the journal replay cannot).
function Restore-VxBiosSetEntryCore($E, [string]$Password = '') {
    $deny = Test-VxBiosSetEntryAllowed $E
    if ($deny) { throw $deny }
    if (-not [bool](Get-VxProp $E 'applied' $true)) { return $false }
    $vendor = [string]$E.vendor
    $iface = Get-VxBiosVendorIface $vendor
    if (-not $iface.available) { throw ('Die Herstellerschnittstelle ist nicht mehr verfügbar: ' + [string]$iface.reason) }
    $pwSet = Get-VxBiosVendorPasswordSet $iface
    if ($pwSet -eq $true -and -not $Password) { throw 'Dein BIOS hat ein Passwort. Setze die Einstellung unter Gesundheit › BIOS-Check › Rückgängig mit dem Passwort zurück.' }
    $before = [string](Get-VxProp $E 'before' '')
    if (-not $before) { throw 'Der alte Wert ist nicht gespeichert.' }
    $r = Set-VxBiosVendorAttr $iface ([string]$E.name) $before $Password
    if (-not $r.ok) { throw ('Das BIOS hat den alten Wert nicht angenommen: ' + [string]$r.message) }
    return $true
}

function Restore-VxBiosSetEntry($J, $E) {
    $null = Restore-VxBiosSetEntryCore $E ''
}

# ------------------------------------------------------------------ job: bios-settings-apply

# params { goals: [ids], password?, suspendBitLocker? (default true), confirm: true }
function Invoke-VxBiosSettingsApplyJob($Params) {
    $ctx = $global:VxCtx
    $password = [string](Get-VxProp $Params 'password' '')
    # the password must not stay on the job record
    try { if ($Params -is [System.Collections.IDictionary] -and $Params.Contains('password')) { $Params['password'] = $null } } catch { $null = $_ }
    $wanted = @(@(Get-VxProp $Params 'goals' @()) | ForEach-Object { [string]$_ })
    if (-not [bool](Get-VxProp $Params 'confirm' $false)) { throw 'Bitte bestätige die Änderung ausdrücklich.' }
    if ($wanted.Count -eq 0) { throw 'Es wurde nichts ausgewählt.' }
    Set-VxProgress 0.05 'Prüfe deinen PC ...'
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $plan = Get-VxBiosSettingsPlan $facts $raw $data
    if (-not $plan.writable) { throw ('Auf diesem PC kann VELOX keine BIOS-Einstellungen setzen. ' + [string]$(if ($plan.readOnlyText) { $plan.readOnlyText } else { $plan.unavailableReason })) }
    $chosen = @()
    foreach ($id in $wanted) {
        $g = @($plan.goals | Where-Object { $_.id -eq $id })
        if ($g.Count -eq 0) { throw ("Die Einstellung '$id' passt nicht zu diesem PC (oder ist schon erledigt).") }
        if (-not $g[0].canApply) { throw ('„' + [string]$g[0].title + '“ kann VELOX hier nicht setzen: ' + [string]$g[0].reason) }
        $chosen += $g[0]
    }
    if ($plan.passwordSet -eq $true -and -not $password) {
        Set-VxProgress 1 'BIOS-Passwort nötig'
        return [ordered]@{ ok = $false; needsPassword = $true; message = 'Dein BIOS ist mit einem Passwort geschützt. VELOX fragt danach, speichert es aber nirgends.'; results = @() }
    }
    # BitLocker: Secure Boot / TPM change what BitLocker measures
    $needBl = (@($chosen | Where-Object { $_.bitlocker -eq 'suspend' }).Count -gt 0 -and [string]$facts.bitlocker.state -eq 'on')
    $suspend = [bool](Get-VxProp $Params 'suspendBitLocker' $true)
    $paused = $false
    if ($needBl -and $suspend) {
        Set-VxProgress 0.2 'Pausiere BitLocker für den nächsten Neustart ...'
        if ($ctx.Simulate) { Write-VxLog 'info' '[Testmodus] BitLocker würde für genau einen Neustart pausiert.'; $paused = $true }
        else {
            $okb = $false
            try { $okb = Suspend-VxBitLockerOnce } catch { $okb = $false }
            if (-not $okb) { throw 'BitLocker konnte nicht pausiert werden – es wurde nichts am BIOS geändert. Halte deinen Wiederherstellungsschlüssel bereit (aka.ms/myrecoverykey) und versuche es erneut.' }
            $paused = $true
        }
    }
    $bootAt = Get-VxBiosBootTimeIso
    $J = New-VxJournal 'bios' 'BIOS-Einstellungen'
    $results = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($g in $chosen) {
        Test-VxCancel
        $i++
        Set-VxProgress (0.3 + 0.55 * ($i / $chosen.Count)) ('Setze „' + [string]$g.title + '“ ...')
        $at = $g.attribute
        $entry = [ordered]@{ op = 'biosset'; vendor = [string]$plan.vendor; interface = [string]$plan.interface.id; goal = [string]$g.id; name = [string]$at.name; before = [string]$at.current; after = [string]$at.target; applied = $true; at = (Get-VxNowIso) }
        Add-VxJournalEntry $J $entry
        $iface = Get-VxBiosVendorIface ([string]$plan.vendor)
        $r = Set-VxBiosVendorAttr $iface ([string]$at.name) ([string]$at.target) $password
        $okw = [bool]$r.ok
        $msg = [string]$r.message
        if ($okw) {
            # read it back: the BIOS must report the new value as current or pending
            $back = @(Get-VxBiosVendorAttrs $iface $data | Where-Object { $_.name -eq [string]$at.name })
            if ($back.Count -gt 0) {
                $cur = [string]$back[0].current; $pen = [string]$back[0].pending
                if (-not ([string]::Equals($cur, [string]$at.target, [StringComparison]::OrdinalIgnoreCase) -or [string]::Equals($pen, [string]$at.target, [StringComparison]::OrdinalIgnoreCase))) {
                    # cctk and Lenovo show the new value only after the restart: only fail when the value is clearly unchanged AND the vendor said nothing
                    if ([string]$iface.id -eq 'dcim-wmi' -or [string]$iface.id -eq 'hp-wmi') { $okw = $false; $msg = 'Das BIOS hat die Änderung nicht übernommen.' }
                }
            }
        }
        $entry['applied'] = $okw
        # the journal keeps this entry object: the finished <id>.json carries the final 'applied'
        [void]$results.Add([ordered]@{ goal = [string]$g.id; title = [string]$g.title; name = [string]$at.name; before = [string]$at.current; after = [string]$at.target; ok = $okw; message = $msg })
        if ($okw) {
            Write-VxLog 'ok' ('BIOS: „{0}“ steht jetzt auf „{1}“ (vorher „{2}“) – wirksam nach dem Neustart.' -f [string]$g.title, [string]$at.target, [string]$at.current)
        } else {
            Write-VxLog 'warn' ('BIOS: „{0}“ wurde nicht geändert: {1}' -f [string]$g.title, $msg)
        }
    }
    $password = ''
    $backupId = Complete-VxJournal $J
    $okGoals = @($results | Where-Object { $_.ok })
    foreach ($r in $okGoals) {
        $g = @($chosen | Where-Object { $_.id -eq $r.goal })[0]
        Add-VxBiosPendingEntry ([ordered]@{ kind = 'setting'; goal = [string]$g.id; title = [string]$g.title; vendor = [string]$plan.vendor; attr = [string]$r.name; from = [string]$r.before; to = [string]$r.after; backupId = [string]$backupId; appliedAt = (Get-VxNowIso); bootAtApply = [string]$bootAt })
    }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{
        ok = ($okGoals.Count -gt 0); results = $results.ToArray(); backupId = $backupId; rebootNeeded = ($okGoals.Count -gt 0)
        bitlockerPaused = $paused; appliesOn = [string]$plan.appliesOn
        nextStep = $(if ($okGoals.Count -gt 0) { 'Starte den PC jetzt neu (Neustart, nicht Herunterfahren). VELOX prüft danach selbst, was jetzt gilt.' } else { 'Nichts wurde geändert.' })
    }
}

# ------------------------------------------------------------------ job: bios-settings-revert

# params { backupId, password? }
function Invoke-VxBiosSettingsRevertJob($Params) {
    $password = [string](Get-VxProp $Params 'password' '')
    try { if ($Params -is [System.Collections.IDictionary] -and $Params.Contains('password')) { $Params['password'] = $null } } catch { $null = $_ }
    $id = [string](Get-VxProp $Params 'backupId' '')
    $b = Read-VxBackup $id
    if ($null -eq $b) { throw 'Diese Sicherung gibt es nicht.' }
    $entries = @(@(Get-VxProp $b 'entries' @()) | Where-Object { [string](Get-VxProp $_ 'op' '') -eq 'biosset' })
    if ($entries.Count -eq 0) { throw 'In dieser Sicherung stehen keine BIOS-Einstellungen.' }
    $results = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($e in $entries) {
        Test-VxCancel
        $i++
        Set-VxProgress (0.1 + 0.8 * ($i / $entries.Count)) ('Setze „' + [string]$e.name + '“ zurück ...')
        $ok = $false; $msg = ''
        try { $ok = (Restore-VxBiosSetEntryCore $e $password); if (-not $ok) { $msg = 'Diese Änderung wurde nie angewendet.' } } catch { $msg = [string]$_.Exception.Message }
        if ($password) { $msg = $msg.Replace($password, '***') }
        [void]$results.Add([ordered]@{ goal = [string](Get-VxProp $e 'goal' ''); name = [string]$e.name; to = [string]$e.before; ok = $ok; message = $msg })
        if ($ok) { Write-VxLog 'ok' ('BIOS: „{0}“ wird auf „{1}“ zurückgesetzt – wirksam nach dem Neustart.' -f [string]$e.name, [string]$e.before); Set-VxBiosPendingStatus $id ([string](Get-VxProp $e 'goal' '')) 'reverted' }
        else { Write-VxLog 'warn' ('BIOS: „{0}“ ließ sich nicht zurücksetzen: {1}' -f [string]$e.name, $msg) }
    }
    $password = ''
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ ok = (@($results | Where-Object { $_.ok }).Count -gt 0); results = $results.ToArray(); rebootNeeded = (@($results | Where-Object { $_.ok }).Count -gt 0) }
}
