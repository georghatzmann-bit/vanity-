# VELOX - core/BiosPlan.ps1
# BIOS-Plan fuer Mainboards (ASUS, MSI, Gigabyte, ASRock): ALLE Ziele in EINER Liste, je Ziel der exakte Menuepfad dieses
# Herstellers - dazu "Neustart ins BIOS" (bios-reboot) und danach die automatische Nachpruefung (bios-recheck).
# VELOX aendert im BIOS nichts selbst; es sagt, was fehlt und wohin man klickt. Spannungen, Takte, Lüfter: nie automatisch,
# riskantes Feintuning (PBO, Curve Optimizer, Timings, Power-Limits) nur als OPTIONALER Hinweis mit Risiko-Chip, nie vorausgewaehlt.
#
#   bios-plan  { }   liest den PC (wie bios-scan), baut die Liste; nur lesen
# Nur Funktionsdefinitionen.

function Get-VxBoardPlanData {
    $ctx = $global:VxCtx
    if ($ctx.Cache.ContainsKey('boardPlanData')) { return $ctx.Cache['boardPlanData'] }
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.DataDir, 'bios'), 'board-plan.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'bios'), 'board-plan.json') }
    if (-not [IO.File]::Exists($f)) { throw 'Die BIOS-Plan-Daten (data\bios\board-plan.json) fehlen.' }
    $d = Read-VxJsonFile $f
    $ctx.Cache['boardPlanData'] = $d
    return $d
}

# nvidia-smi -q -d PCIE (English on every Windows language): what the board and the card report as their maximum.
# The CURRENT generation is deliberately not used - a card in idle clocks its link down on purpose.
# -> @{ known; deviceGen; hostGen; widthMax; status = ok | todo | unknown; note }
function Get-VxPcieInfo([string]$Text) {
    $o = [ordered]@{ known = $false; deviceGen = 0; hostGen = 0; widthMax = 0; status = 'unknown'; note = '' }
    if (-not $Text) { return $o }
    $dev = [regex]::Match($Text, '(?im)^\s*Device Max\s*:\s*(\d+)')
    $hostM = [regex]::Match($Text, '(?im)^\s*Host Max\s*:\s*(\d+)')
    $lw = $Text.IndexOf('Link Width', [StringComparison]::OrdinalIgnoreCase)
    $w = $null
    if ($lw -ge 0) { $w = [regex]::Match($Text.Substring($lw), '(?im)^\s*Max\s*:\s*(\d+)x') }
    if (-not $dev.Success -or -not $hostM.Success) { return $o }
    $o.known = $true
    $o.deviceGen = [int]$dev.Groups[1].Value; $o.hostGen = [int]$hostM.Groups[1].Value
    if ($null -ne $w -and $w.Success) { $o.widthMax = [int]$w.Groups[1].Value }
    $why = @()
    if ($o.hostGen -lt $o.deviceGen) { $why += ('Deine Karte kann PCIe {0}.0, der Steckplatz meldet nur {1}.0.' -f $o.deviceGen, $o.hostGen) }
    if ($o.widthMax -gt 0 -and $o.widthMax -lt 16) { $why += ('Die Karte ist nur mit x{0} statt x16 angebunden.' -f $o.widthMax) }
    if ($why.Count -gt 0) {
        $o.status = 'todo'
        $o.note = (($why -join ' ') + ' Bei älteren Boards ist das die Grenze der Hardware – sonst steht die Einstellung im BIOS zu niedrig.')
    } else {
        $o.status = 'ok'
        $o.note = ('Karte und Steckplatz melden PCIe {0}.0 mit x{1}.' -f $o.deviceGen, $(if ($o.widthMax -gt 0) { $o.widthMax } else { 16 }))
    }
    return $o
}

# Same rule as stepsFor() of the page and the phone page: own steps of the vendor, else the generic ones; a CPU-specific list picks amd / intel / any.
function Select-VxPlanSteps($Item, [string]$Vendor, [string]$Cpu) {
    $s = Get-VxProp $Item 'steps'
    $pick = {
        param($list, $fallback)
        if ($null -eq $list) { return @($fallback) }
        if ($list -is [string]) { return @($list) }
        if ($list -is [System.Collections.IList]) { return @($list | ForEach-Object { [string]$_ }) }
        $x = Get-VxProp $list $Cpu
        if ($null -eq $x) { $x = Get-VxProp $list 'any' }
        if ($null -eq $x) { return @($fallback) }
        return @(@($x) | ForEach-Object { [string]$_ })
    }
    $generic = & $pick (Get-VxProp $s 'generic') @()
    $own = $false; $steps = $generic
    if ($Vendor -ne 'generic' -and $null -ne (Get-VxProp $s $Vendor)) { $own = $true; $steps = & $pick (Get-VxProp $s $Vendor) $generic }
    return [ordered]@{ steps = @($steps); own = $own }
}

function Get-VxPlanFirstSentence([string]$Text) {
    $t = ([string]$Text -replace '\s+', ' ').Trim()
    $m = [regex]::Match($t, '^.*?[.!?](?=\s|$)')
    if ($m.Success) { return $m.Value.Trim() }
    return $t
}

# -> the plan object (see Invoke-VxBiosPlanJob)
function Get-VxBiosPlan($Raw, $Facts, $Report, $Data) {
    $pd = Get-VxBoardPlanData
    $vendor = [string]$Report.vendor
    $cpu = [string]$Report.cpuVendor
    $vt = Get-VxProp $Data.vendors $vendor
    if ($null -eq $vt) { $vt = $Data.vendors.generic }
    $byId = @{}
    foreach ($it in @($Data.items)) { $byId[[string]$it.id] = $it }
    $rows = @{}
    foreach ($r in @($Report.items)) { $rows[[string]$r.id] = $r }
    $pcie = Get-VxPcieInfo ([string](Get-VxProp $Raw 'nvidiaSmiPcie' ''))
    $groups = New-Object System.Collections.ArrayList
    foreach ($g in @($pd.groups)) {
        $list = New-Object System.Collections.ArrayList
        foreach ($id in @($g.items)) {
            $text = $null; $row = $null; $status = ''; $note = ''; $needed = @(); $verified = @()
            if ($id -eq 'gpu-pcie') {
                if (-not $pcie.known) { continue }
                $text = $pd.extras.'gpu-pcie'
                $status = [string]$pcie.status; $note = [string]$pcie.note
            } else {
                if (-not $byId.ContainsKey($id) -or -not $rows.ContainsKey($id)) { continue }
                $text = $byId[$id]; $row = $rows[$id]
                $status = [string]$row.status; $note = [string]$row.note; $needed = @($row.neededBy)
                $verified = @(Get-VxProp $text 'verified' @())
            }
            if (@($g.include) -notcontains $status) { continue }
            $st = Select-VxPlanSteps $text $vendor $cpu
            $sel = ([bool]$g.preselected -and @('todo', 'unknown') -contains $status -and [string]$g.kind -eq 'setting')
            [void]$list.Add([ordered]@{
                    id = [string]$id; code = [string](Get-VxProp $text 'code' ''); title = [string]$text.title; why = (Get-VxPlanFirstSentence ([string]$text.why)); whyFull = [string]$text.why
                    info = [string](Get-VxProp $text 'info' ''); risk = [string](Get-VxProp $text 'risk' 'safe'); status = $status; note = $note; neededBy = $needed
                    steps = @($st.steps); ownSteps = [bool]$st.own; verified = (@($verified) -contains $vendor); selected = $sel; kind = [string]$g.kind
                })
        }
        if ($list.Count -eq 0) { continue }
        [void]$groups.Add([ordered]@{ id = [string]$g.id; kind = [string]$g.kind; title = [string]$g.title; text = [string]$g.text; advancedOnly = [bool]$g.advancedOnly; preselected = [bool]$g.preselected; items = $list.ToArray() })
    }
    $sel = 0; $total = 0
    foreach ($g in $groups) { foreach ($i in @($g.items)) { $total++; if ($i.selected) { $sel++ } } }
    $legacy = ([string]$Facts.firmware.mode -eq 'legacy')
    $warn = @()
    if ($legacy) {
        $w = @(@($Data.warnings) | Where-Object { [string]$_.id -eq 'legacy-boot' })
        if ($w.Count -gt 0) { $warn += [ordered]@{ id = 'legacy-boot'; title = [string]$w[0].title; text = [string]$w[0].text } }
    }
    return [ordered]@{
        vendor = $vendor; vendorName = [string]$vt.name; model = [string]$Facts.board.model; cpuVendor = $cpu
        biosKey = [string]$vt.biosKey; advancedKey = [string]$vt.advanced; saveKey = [string]$vt.save; help = [string]$vt.help
        pathNote = [string]$Data.general.pathNote; saveNote = [string]$Data.general.saveNote; recoveryUrl = [string]$Data.general.recoveryUrl
        groups = $groups.ToArray(); selectedCount = $sel; total = $total; legacy = $legacy; warnings = $warn
        pcie = $(if ($pcie.known) { $pcie } else { $null })
        honest = 'VELOX ändert im BIOS nichts selbst – bei deinem Mainboard gibt es dafür keine offizielle Schnittstelle. Es zeigt dir, was fehlt und wohin du klickst, und prüft danach selbst, was jetzt gilt.'
    }
}

function Invoke-VxBiosPlanJob($Params) {
    Set-VxProgress 0.1 'Lese BIOS und Mainboard ...'
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    Test-VxCancel
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    Set-VxProgress 0.6 'Baue deine Liste ...'
    $rep = Get-VxBiosReport $facts $data
    $plan = Get-VxBiosPlan $raw $facts $rep $data
    $pending = Get-VxBiosPendingSummary
    Write-VxLog 'ok' ('BIOS-Plan: {0} Punkte, {1} davon vorgewählt.' -f $plan.total, $plan.selectedCount)
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ plan = $plan; reboot = (Get-VxBiosRebootInfo $facts); pending = $pending; scanned = (Get-VxNowIso) }
}

# ------------------------------------------------------------------ after the restart: what the plan can check

# Goals of the plan that bios-recheck can verify from the facts (fact + wanted value). The five goals of vendor-settings.json are
# verified there; this adds the plan-only ones. -> @{ fact; is } or $null
function Get-VxBiosPlanVerify([string]$Goal) {
    switch ($Goal) {
        'uefi-csm' { return @{ fact = 'firmware.csm'; is = 'off' } }
    }
    return $null
}

# Written by bios-reboot { watch } the moment the user starts the restart into the BIOS: one waiting entry per goal that the recheck can
# verify and that is not set yet. Names and wanted values only - nothing else. -> the goal ids that are watched
function Add-VxBiosPlanWatch([string[]]$Goals) {
    $data = Import-VxBiosData
    $vdata = Import-VxBiosVendorData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $rep = Get-VxBiosReport $facts $data
    $boot = Get-VxBiosBootTimeIso
    $watched = New-Object System.Collections.Generic.List[string]
    foreach ($id in @($Goals | Select-Object -Unique)) {
        $verifiable = (@($vdata.goals | Where-Object { [string]$_.id -eq $id -and [string]$_.id -ne 'virtualization' }).Count -gt 0) -or ($null -ne (Get-VxBiosPlanVerify $id))
        if (-not $verifiable) { continue }
        $row = @($rep.items | Where-Object { [string]$_.id -eq $id })
        if ($row.Count -eq 0 -or [string]$row[0].status -eq 'ok') { continue }
        $item = @($data.items | Where-Object { [string]$_.id -eq $id })[0]
        Add-VxBiosPendingEntry ([ordered]@{ kind = 'setting'; goal = $id; title = [string]$item.title; vendor = [string]$rep.vendor; attr = ''; from = 'fehlt'; to = 'im BIOS einstellen'; backupId = ''; appliedAt = (Get-VxNowIso); bootAtApply = [string]$boot; source = 'plan' })
        $watched.Add($id)
    }
    return $watched.ToArray()
}
