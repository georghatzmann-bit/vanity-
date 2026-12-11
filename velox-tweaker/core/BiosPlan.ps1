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
    try { $plan = Add-VxBiosPlanAiGroup $plan $facts $rep $raw $data } catch { Write-VxFileLog 'warn' ('BIOS-Plan: Auswahl von Claude Code nicht eingebaut: ' + $_.Exception.Message) }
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

# ==================================================================== VELOX 4.2: optional goals, hard limits, one-click flow
#
# Claude Code (KI-Analyse) may pick OPTIONAL performance goals in addition to the core ones and VELOX pre-ticks them - but only
# vendor-default levels ("Auto / Standard / an": XMP/EXPO profile 1, Resizable BAR, PBO "Auto", C-States "Auto", PCIe "Auto", fan profile
# "Standard"). The list lives in data/bios/optional-goals.json; its "limits" are enforced HERE and in ConvertTo-VxAnalysisResult - never
# only by the UI: manual voltages, multipliers / clocks, Curve-Optimizer values, RAM timings / voltage, power limits above the vendor values
# and switching Secure Boot / TPM off are never automatic and never ticked.
#
#   Get-VxBiosOptionalData        the data file
#   Test-VxBiosManualGoal         '' or the German reason why an id / level is never automatic
#   Get-VxBiosGoalPolicy          { standard; whenNeeded; hintOnly; optional } for a goal id
#   Get-VxBiosAntiCheatNames      games on this PC whose anti-cheat needs Secure Boot / TPM (or is on the anti-cheat list)
#   Get-VxBiosOptionalGoals       the optional goals that fit this PC (with the vendor's menu path)
#   bios-oneclick-plan  { }       read-only: everything "Alles vorbereiten" shows (goals incl. the optional ones of Claude Code, the 2-3 keys that stay)
#   bios-download-poll  { }       read-only, local only: is the BIOS file in the download folder yet?

function Get-VxBiosOptionalData {
    $ctx = $global:VxCtx
    if ($ctx.Cache.ContainsKey('biosOptionalData')) { return $ctx.Cache['biosOptionalData'] }
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.DataDir, 'bios'), 'optional-goals.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'bios'), 'optional-goals.json') }
    if (-not [IO.File]::Exists($f)) { throw 'Die Daten der optionalen BIOS-Ziele (data\bios\optional-goals.json) fehlen.' }
    $d = Read-VxJsonFile $f
    $ctx.Cache['biosOptionalData'] = $d
    return $d
}

# '' = fine. Otherwise the reason. $Id = goal id, $Level = the level Claude Code named (optional).
function Test-VxBiosManualGoal([string]$Id, [string]$Level = '') {
    $lim = (Get-VxBiosOptionalData).limits
    $txt = [string]$lim.text
    if (@($lim.manualIds) -contains $Id) { return $txt }
    if ($Id -and [regex]::IsMatch($Id, [string]$lim.manualPattern)) { return $txt }
    $lv = ([string]$Level).Trim().ToLowerInvariant()
    if ($lv -and @($lim.manualLevels) -contains $lv) { return ('Eigene Werte (' + $lv + ') setzt VELOX nie automatisch. ' + $txt) }
    return ''
}

# Secure Boot / TPM are only ever switched ON. -> '' or the reason (names the anti-cheat game when there is one)
function Test-VxBiosSwitchOff([string]$Id, [string]$Level, [string[]]$AntiCheat) {
    $lim = (Get-VxBiosOptionalData).limits
    $lv = ([string]$Level).Trim().ToLowerInvariant()
    if (@($lim.neverOffGoals) -contains $Id -and $lv -and @($lim.offLevels) -contains $lv) {
        if (@($AntiCheat).Count -gt 0) { return ('Secure Boot und TPM bleiben an: ' + ((@($AntiCheat) | Select-Object -First 3) -join ', ') + ' braucht sie für den Anti-Cheat. VELOX schaltet sie nie ab.') }
        return 'Secure Boot und TPM schaltet VELOX nie ab – es stellt sie nur an.'
    }
    return ''
}

function Get-VxBiosGoalPolicy([string]$Id) {
    $d = Get-VxBiosOptionalData
    $own = @($d.optional | Where-Object { [string]$_.id -eq $Id }).Count -gt 0
    return [ordered]@{
        standard = (@($d.standardPreselect) -contains $Id); whenNeeded = (@($d.preselectWhenNeeded) -contains $Id); hintOnly = (@($d.hintOnly) -contains $Id)
        optional = ($own -or $Id -eq 'gpu-pcie' -or $Id -eq 'intel-baseline')
    }
}

# Names of the games (BIOS-Check list + detected games) whose anti-cheat needs Secure Boot / TPM.
function Get-VxBiosAntiCheatNames($Report, $Games) {
    $lim = (Get-VxBiosOptionalData).limits
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($g in @($Report.games)) {
        $n = [string](Get-VxProp $g 'name' '')
        if (-not $n) { continue }
        $needs = @(Get-VxProp $g 'needs' @())
        if (@($needs | Where-Object { @($lim.antiCheatNeeds) -contains [string]$_ }).Count -gt 0 -and -not $out.Contains($n)) { $out.Add($n) }
    }
    foreach ($g in @($Games)) {
        $n = [string](Get-VxProp $g 'name' '')
        $k = ([string](Get-VxProp $g 'id' '') + ' ' + $n)
        if ($n -and [regex]::IsMatch($k, [string]$lim.antiCheatPattern) -and -not $out.Contains($n)) { $out.Add($n) }
    }
    return $out.ToArray()
}

# The optional goals that fit THIS PC. -> list of { id; title; why; info; risk; level; levelText; status; note; section; ways; steps; ownSteps }
function Get-VxBiosOptionalGoals($Facts, $Report, $Raw) {
    $d = Get-VxBiosOptionalData
    $pd = Get-VxBoardPlanData
    $vendor = [string]$Report.vendor
    $cpu = [string]$Report.cpuVendor
    $out = New-Object System.Collections.ArrayList
    foreach ($o in @($d.optional)) {
        if ((Test-VxBiosWhen (Get-VxProp $o 'when' $null) $Facts)) { continue }
        $st = Select-VxPlanSteps $o $vendor $cpu
        [void]$out.Add([ordered]@{ id = [string]$o.id; code = [string]$o.code; title = [string]$o.title; why = [string]$o.why; info = [string]$o.info; risk = [string]$o.risk; level = [string]$o.level; levelText = [string]$o.levelText
                status = 'unknown'; note = [string]$o.levelText; section = 'optional'; ways = @('menu'); steps = @($st.steps); ownSteps = [bool]$st.own; siteCode = [string]$o.code })
    }
    # PCIe link of the graphics card: the one extra goal VELOX can measure (nvidia-smi); only when it measured too little
    $pcie = Get-VxPcieInfo ([string](Get-VxProp $Raw 'nvidiaSmiPcie' ''))
    if ($pcie.known -and [string]$pcie.status -eq 'todo' -and $Facts.formFactor -eq 'desktop') {
        $x = $pd.extras.'gpu-pcie'
        $st = Select-VxPlanSteps $x $vendor $cpu
        [void]$out.Add([ordered]@{ id = 'gpu-pcie'; code = 'gp'; title = [string]$x.title; why = [string]$x.why; info = [string]$x.info; risk = 'safe'; level = 'auto'; levelText = '„Auto“ oder die höchste Generation deiner Karte'
                status = 'todo'; note = [string]$pcie.note; section = 'optional'; ways = @('menu'); steps = @($st.steps); ownSteps = [bool]$st.own; siteCode = '' })
    }
    return $out.ToArray()
}

# ------------------------------------------------------------------ bios-plan: the group "Von Claude Code ausgewählt"

# Adds what the stored KI-Analyse picked (ways 'menu') to the plan: existing items get the reason and a tick, optional goals that the
# plan did not list yet form their own group. Only with Claude Code ready; without it the plan stays exactly as it was.
function Add-VxBiosPlanAiGroup($Plan, $Facts, $Report, $Raw, $Data) {
    $gs = Get-VxCcGateState
    if (-not $gs.ready) { return $Plan }
    $st = Get-VxAnalysisReadStore
    $an = $null
    if ($null -ne $st) { $an = Get-VxProp $st 'result' }
    if ($null -eq $an) { return $Plan }
    $steps = @(@((Get-VxProp (Get-VxProp $an 'bios') 'steps' @())) | Where-Object { [string]$_.way -eq 'menu' -and [bool]$_.preselected })
    if ($steps.Count -eq 0) { return $Plan }
    $vendor = [string]$Report.vendor; $cpu = [string]$Report.cpuVendor
    $opt = @{}
    foreach ($o in @(Get-VxBiosOptionalGoals $Facts $Report $Raw)) { $opt[[string]$o.id] = $o }
    $byId = @{}
    foreach ($it in @($Data.items)) { $byId[[string]$it.id] = $it }
    $rows = @{}
    foreach ($r in @($Report.items)) { $rows[[string]$r.id] = $r }
    $picked = @{}
    foreach ($s in $steps) { $picked[[string]$s.goal] = $s }
    $newItems = New-Object System.Collections.ArrayList
    $groups = New-Object System.Collections.ArrayList
    foreach ($g in @($Plan.groups)) {
        $keep = New-Object System.Collections.ArrayList
        foreach ($i in @($g.items)) {
            $id = [string]$i.id
            if ($picked.ContainsKey($id)) {
                if ([string]$g.kind -eq 'setting') {
                    $i['aiPick'] = $true; $i['aiReason'] = [string]$picked[$id].reason; $i['selected'] = $true
                    [void]$keep.Add($i)
                } else {
                    # a hint / risky-group item that Claude Code picked moves up into the new group (never twice on the page)
                    $i['aiPick'] = $true; $i['aiReason'] = [string]$picked[$id].reason; $i['selected'] = $true; $i['kind'] = 'setting'
                    [void]$newItems.Add($i)
                }
                $picked[$id] = $null
            } else { [void]$keep.Add($i) }
        }
        if ($keep.Count -eq 0) { continue }
        $g2 = [ordered]@{}
        foreach ($k in $g.Keys) { $g2[$k] = $g[$k] }
        $g2['items'] = $keep.ToArray()
        [void]$groups.Add($g2)
    }
    foreach ($stp in $steps) {
        $id = [string]$stp.goal
        $s = $picked[$id]
        if ($null -eq $s) { continue }
        if ($opt.ContainsKey($id)) {
            $o = $opt[$id]
            [void]$newItems.Add([ordered]@{ id = $id; code = [string]$o.code; title = [string]$o.title; why = (Get-VxPlanFirstSentence ([string]$o.why)); whyFull = [string]$o.why; info = [string]$o.info; risk = [string]$o.risk; status = [string]$o.status; note = [string]$o.note; neededBy = @()
                    steps = @($o.steps); ownSteps = [bool]$o.ownSteps; verified = $false; selected = $true; kind = 'setting'; aiPick = $true; aiReason = [string]$s.reason; level = [string]$o.level; levelText = [string]$o.levelText; siteCode = [string]$o.siteCode })
        } elseif ($byId.ContainsKey($id) -and $rows.ContainsKey($id)) {
            $text = $byId[$id]; $row = $rows[$id]
            $stp = Select-VxPlanSteps $text $vendor $cpu
            [void]$newItems.Add([ordered]@{ id = $id; code = [string](Get-VxProp $text 'code' ''); title = [string]$text.title; why = (Get-VxPlanFirstSentence ([string]$text.why)); whyFull = [string]$text.why; info = [string](Get-VxProp $text 'info' ''); risk = [string](Get-VxProp $text 'risk' 'safe')
                    status = [string]$row.status; note = [string]$row.note; neededBy = @($row.neededBy); steps = @($stp.steps); ownSteps = [bool]$stp.own; verified = $false; selected = $true; kind = 'setting'; aiPick = $true; aiReason = [string]$s.reason })
        }
    }
    if ($newItems.Count -gt 0) {
        $ai = [ordered]@{ id = 'ai'; kind = 'setting'; title = 'Von Claude Code für dich ausgewählt'; text = 'Claude Code hat diese Punkte für deinen PC ausgewählt – nur Hersteller-Stufen wie „Auto“ oder „Standard“, nie eigene Werte. Du kannst jeden Punkt abwählen.'
            preselected = $true; advancedOnly = $false; items = $newItems.ToArray() }
        $list = New-Object System.Collections.ArrayList
        [void]$list.Add($ai)
        foreach ($g in $groups) { [void]$list.Add($g) }
        $groups = $list
    }
    $sel = 0; $total = 0
    foreach ($g in $groups) { foreach ($i in @($g.items)) { $total++; if ($i.selected) { $sel++ } } }
    $Plan['groups'] = $groups.ToArray(); $Plan['selectedCount'] = $sel; $Plan['total'] = $total; $Plan['aiPicked'] = $steps.Count
    return $Plan
}

# ------------------------------------------------------------------ bios-oneclick-plan

# Goals that bios-recheck can verify (everything else: "kann nur das BIOS sagen")
function Test-VxBiosGoalMeasurable([string]$Goal) {
    $vdata = Import-VxBiosVendorData
    if (@($vdata.goals | Where-Object { [string]$_.id -eq $Goal -and [string]$_.id -ne 'virtualization' }).Count -gt 0) { return $true }
    return ($null -ne (Get-VxBiosPlanVerify $Goal))
}

# The 2-3 keys that stay with the user on a board without a Windows interface.
function Get-VxBiosLastPressKeys($Plan, $FlashName, $FlashKeys) {
    $fk = { param($t, $fallback) $m = [regex]::Match([string]$t, '\bF\d{1,2}\b'); if ($m.Success) { return $m.Value } return $fallback }
    $k = New-Object System.Collections.ArrayList
    [void]$k.Add([ordered]@{ key = [string]$Plan.biosKey; what = 'BIOS öffnen – VELOX startet den PC direkt hinein, die Taste brauchst du nur, falls das nicht klappt.' })
    if ($Plan.advancedKey) {
        $w = [string]$Plan.advancedKey
        $m = [regex]::Match($w, '^F\d{1,2}\s+schaltet zwischen (.+?) um\.?$')
        if ($m.Success) { $w = 'Zwischen ' + $m.Groups[1].Value + ' wechseln' }
        [void]$k.Add([ordered]@{ key = (& $fk $Plan.advancedKey 'F7'); what = $w })
    }
    $sw = [string]$Plan.saveKey
    $m2 = [regex]::Match($sw, '^F\d{1,2} und dann „(.+?)“ = (.+?)\.?$')
    if ($m2.Success) { $t = [string]$m2.Groups[2].Value; $sw = $t.Substring(0, 1).ToUpperInvariant() + $t.Substring(1) + ' – danach „' + $m2.Groups[1].Value + '“ wählen' }
    [void]$k.Add([ordered]@{ key = (& $fk $Plan.saveKey 'F10'); what = $sw })
    return $k.ToArray()
}

function Invoke-VxBiosOneClickPlanJob($Params) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.1 'Lese deinen PC ...'
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $rep = Get-VxBiosReport $facts $data
    $caps = Get-VxBiosCapabilities
    $gs = Get-VxCcGateState
    $mode = 'none'
    if ([bool]$caps.settingsWritable) { $mode = 'wmi' } elseif ([bool]$caps.boardFlash) { $mode = 'board' }
    $out = [ordered]@{ ok = $true; mode = $mode; vendor = [string]$caps.vendor; vendorName = [string]$caps.vendorName; claudeCode = [ordered]@{ ready = [bool]$gs.ready; state = [string]$gs.state }
        analysis = $null; goals = @(); watch = @(); unmeasurable = @(); update = $null; needsStick = $false; lastPress = $null; reboot = (Get-VxBiosRebootInfo $facts); countdownSec = 30; bitlocker = [string]$facts.bitlocker.state; passwordSet = $null; honest = '' }
    $st = Get-VxAnalysisReadStore
    $an = $null
    if ($null -ne $st) { $an = Get-VxProp $st 'result' }
    if (-not $gs.ready -or $null -eq $an) {
        $out.ok = $false
        $out.reason = $(if (-not $gs.ready) { 'Der Ein-Klick-Ablauf braucht Claude Code (installiert und angemeldet).' } else { 'Claude Code hat deinen PC noch nicht analysiert.' })
        Set-VxProgress 1 'Fertig'
        return $out
    }
    $bios = Get-VxProp $an 'bios'
    $opt = @{}
    foreach ($o in @(Get-VxBiosOptionalGoals $facts $rep $raw)) { $opt[[string]$o.id] = $o }
    $byId = @{}
    foreach ($it in @($data.items)) { $byId[[string]$it.id] = $it }
    $plan = $null
    if ($mode -eq 'board') { $plan = Get-VxBiosPlan $raw $facts $rep $data }
    $goals = New-Object System.Collections.ArrayList
    $watch = New-Object System.Collections.Generic.List[string]
    $unm = New-Object System.Collections.Generic.List[string]
    foreach ($s in @(Get-VxProp $bios 'steps' @())) {
        $id = [string]$s.goal
        $text = $null; $why = ''
        if ($opt.ContainsKey($id)) { $text = $opt[$id] } elseif ($byId.ContainsKey($id)) { $text = $byId[$id] }
        $menu = @()
        if ([string]$s.way -eq 'menu' -and $null -ne $text) {
            if ($opt.ContainsKey($id)) { $menu = @($text.steps) } else { $menu = @((Select-VxPlanSteps $text ([string]$rep.vendor) ([string]$rep.cpuVendor)).steps) }
        }
        $pol = Get-VxBiosGoalPolicy $id
        $o = [ordered]@{ goal = $id; title = [string]$s.title; way = [string]$s.way; reason = [string]$s.reason; risk = [string]$s.risk; preselected = [bool]$s.preselected
            optional = ([bool]$pol.optional -or [string](Get-VxProp $s 'section' '') -eq 'optional'); level = [string](Get-VxProp $s 'levelText' ''); menu = $menu; measurable = (Test-VxBiosGoalMeasurable $id); siteCode = $(if ($opt.ContainsKey($id)) { [string]$opt[$id].siteCode } else { '' }) }
        [void]$goals.Add($o)
        if ([bool]$s.preselected -and [string]$s.way -eq 'menu') { $watch.Add($id); if (-not $o.measurable) { $unm.Add($id) } }
    }
    $out.goals = $goals.ToArray(); $out.watch = $watch.ToArray(); $out.unmeasurable = $unm.ToArray()
    $out.analysis = [ordered]@{ id = [string]$an.id; at = [string]$an.at; simulated = [bool](Get-VxProp $an 'simulated' $false); summary = [string]$an.summary; counts = $an.counts }
    $out.update = Get-VxProp $bios 'update'
    $out.needsStick = ($mode -eq 'board' -and $null -ne $out.update -and [string]$out.update.way -eq 'usb-stick')
    if ($mode -eq 'wmi') {
        $sp = Get-VxBiosSettingsPlan $facts $raw $data
        $out.passwordSet = $sp.passwordSet
    }
    if ($mode -eq 'board') {
        $keys = @(Get-VxBiosLastPressKeys $plan '' @())
        $bf = Get-VxBoardFlashData
        $bv = Get-VxProp $bf.vendors ([string]$caps.vendor)
        $flash = $null
        if ($out.needsStick -and $null -ne $bv) { $flash = [ordered]@{ name = [string]$bv.biosFlash.name; steps = @($bv.biosFlash.keys | ForEach-Object { [string]$_ }) } }
        $out.lastPress = [ordered]@{ biosKey = [string]$plan.biosKey; advancedKey = [string]$plan.advancedKey; saveKey = [string]$plan.saveKey; pressList = $keys; flash = $flash; pathNote = [string]$plan.pathNote }
        $out.honest = ('Bei ' + [string]$caps.vendorName + ' gibt es unter Windows keine Schnittstelle fürs BIOS. VELOX erledigt alles andere – Datei, Stick, Liste, Neustart, Nachprüfung. Im BIOS bleiben dir nur ' + $(if ($null -ne $flash) { '3 Tasten (öffnen, Einstellungen setzen, speichern) und das Flashen' } else { 'ein paar Tasten (die Einstellungen setzen, F10 zum Speichern)' }) + ' – VELOX sagt dir genau, welche.')
    } elseif ($mode -eq 'wmi') {
        $out.honest = ('VELOX setzt die Einstellungen über die offizielle Schnittstelle von ' + [string]$caps.vendorName + ' in einem Durchgang. Alles, was dein BIOS nicht meldet, bekommst du als Liste mit Menüpfaden.')
    }
    Write-VxLog 'ok' ('Ein-Klick-Plan: {0} Ziele, davon {1} für die BIOS-Liste.' -f $goals.Count, $watch.Count)
    Set-VxProgress 1 'Fertig'
    return $out
}

# ------------------------------------------------------------------ bios-download-poll

# Local only (no network): is there a fitting BIOS file in the download folder yet? The UI asks every few seconds while it waits.
function Invoke-VxBiosDownloadPollJob($Params) {
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $id = Get-VxBiosUpdateIdentity $raw $facts
    $v = [string]$id.vendor
    if (-not (Test-VxBoardVendor $v)) { return [ordered]@{ ok = $false; found = $false; candidates = @(); best = $null; message = 'Nur für Mainboards von ASUS, MSI, Gigabyte und ASRock.' } }
    $c = @(Get-VxBoardDownloadsCandidates $id $v)
    # is the file newer than the BIOS of this PC? ($null = cannot tell) - a file that is not newer is not flashed "by the way"
    $c = @($c | ForEach-Object {
            $x = $_
            $newer = $null
            if ([string]$x.version) { try { $cmp = Compare-VxBoardVersion ([string]$x.version) ([string]$facts.bios.version); if ($null -ne $cmp) { $newer = ([int]$cmp -gt 0) } } catch { $newer = $null } }
            $x['newer'] = $newer
            $x
        })
    $fit = @($c | Where-Object { [bool]$_.fits })
    $best = $null
    if ($fit.Count -gt 0) { $best = $fit[0] }
    return [ordered]@{ ok = $true; found = ($null -ne $best); candidates = $c; best = $best; vendor = $v; polledAt = (Get-VxNowIso) }
}
