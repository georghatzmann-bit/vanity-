# VELOX - core/AiAnalyze.ps1
# KI-Analyse (VELOX 4.1, docs/ARCHITECTURE.md section 9b): the ONE analysis. VELOX only READS the facts of this PC (hardware, status of the
# tweaks, foreign tweaks, PC-Doktor, BIOS incl. vendor / board / version / XMP / ReBAR / PCIe link / update state, detected games, network test,
# laptop or desktop). Claude Code (claude -p, --tools "" = no tools, no commands on the PC, JSON schema) reads them and decides - for THIS
# system - which catalog tweaks, which BIOS goals with which way (the ways VELOX offers: vendor WMI for Dell / HP / Lenovo, vendor update,
# USB stick + menu path, menu path via the BIOS-Plan), which game profiles, in which order and WHY. VELOX then validates every single entry
# (Select-VxClaudePlan, the Plan-Motor, the BIOS rules) and executes only what passed - Claude Code decides, VELOX never runs an unchecked step.
#
# Safety limits that no answer can override: neverTouch of the BIOS data (passwords, boot order, TPM clear, ...), voltages / clocks / limits /
# fan curves / RAM timings are never automatic (the ids in Get-VxAnalyzeNeverAuto), risky things are never preselected, a firmware update
# needs its own tick + acknowledgement, and on ASUS / MSI / Gigabyte / ASRock the last press in the BIOS stays with the user.
#
#   Get-VxAnalyzeFacts          read-only facts (+ the BIOS helpers the validation needs)
#   Get-VxAnalyzeFingerprint    what makes a stored analysis stale (hardware, BIOS version, goal, wish ... - not the tweak status)
#   ConvertTo-VxAnalysisResult  validates the model's answer -> the analysis the UI shows (steps with reasons, order, preview, dropped)
#   Invoke-VxAiAnalyzeJob       job 'ai-analyze' { goal?, text?, allowRisky?, force?, auto? } -> analysis (cached per fingerprint)
#   Invoke-VxAiAnalyzeApplyJob  job 'ai-analyze-apply' { id, tweaks, games, bios, update, updateAck?, password? } -> report
#   Invoke-VxAnalyzeApi         GET /api/ai/analysis -> the stored analysis (never starts Claude Code)
# Only function definitions.

function Get-VxAnalysisFile { return (Get-VxDataPath ('ai-analysis-' + (Get-VxModeTag) + '.json')) }

# BIOS goals that are never automatic and never ticked for the user: everything about voltages, clocks, limits, fans, RAM timings.
function Get-VxAnalyzeNeverAuto {
    $ids = @('power-limits', 'mem-timings', 'amd-pbo', 'x3d-locked', 'fan-curve')
    try { $ids = @($ids + @((Get-VxBiosOptionalData).limits.manualIds) | Select-Object -Unique) } catch { $null = $_ }
    return $ids
}

function Get-VxAnalysisReadStore {
    $f = Get-VxAnalysisFile
    if (-not [IO.File]::Exists($f)) { return $null }
    try { return (Read-VxJsonFile $f) } catch { return $null }
}

# ------------------------------------------------------------------ facts

function Get-VxAnalyzeGames {
    $ctx = $global:VxCtx
    $list = New-Object System.Collections.ArrayList
    # the game list the advisor uses: read-only (folders of the stores), the last detection is reused for 5 minutes
    $src = @()
    try { $src = @(Get-VxRealGames) } catch { $src = @() }
    if ($src.Count -eq 0) { try { if ($ctx.ContainsKey('GameScan') -and $null -ne $ctx.GameScan) { $src = @($ctx.GameScan.games) } } catch { $src = @() } }
    foreach ($g in $src) {
        $id = [string](Get-VxProp $g 'id' '')
        if (-not (Test-VxGameId $id)) { continue }
        [void]$list.Add([ordered]@{ id = $id; name = [string](Get-VxProp $g 'name' ''); family = [string](Get-VxProp $g 'family' '') })
        if ($list.Count -ge 25) { break }
    }
    if ($list.Count -eq 0) {
        try {
            $known = Get-VxGameKnown
            foreach ($k in @($known.Keys | Sort-Object | Select-Object -First 25)) {
                $e = $known[$k]
                if (Test-VxGameId ([string]$k)) { [void]$list.Add([ordered]@{ id = [string]$k; name = [string](Get-VxProp $e 'name' ''); family = '' }) }
            }
        } catch { $null = $_ }
    }
    return $list.ToArray()
}

# The newest BIOS update offer that "Auf BIOS-Update prüfen" stored (no network here). -> $null or { status; latest; current; kind; ways }
function Get-VxAnalyzeUpdateState($Facts, [string]$Vendor) {
    $f = Get-VxBiosUpdateOfferFile
    $o = $null
    if ([IO.File]::Exists($f)) { try { $o = Read-VxJsonFile $f } catch { $o = $null } }
    if ($null -eq $o) {
        # VELOX 4.2: ASUS / MSI / Gigabyte / ASRock whose vendor page VELOX cannot read (bot protection): no newer version is known, but an OLD BIOS can still be updated over
        # the download folder + USB stick - Claude Code may propose it with that reason; the file must still fit the board and the user flashes in the BIOS.
        if ((Test-VxBoardVendor $Vendor) -and $null -ne $Facts.bios.ageMonths -and [int]$Facts.bios.ageMonths -ge 18) {
            return [ordered]@{ status = 'unknown'; latest = ''; latestDate = ''; current = [string]$Facts.bios.version; kind = 'usb-stick'; checkedAt = ''; ways = @('usb-stick'); ageMonths = [int]$Facts.bios.ageMonths }
        }
        return $null
    }
    $latest = Get-VxProp $o 'latest'
    $lv = [string](Get-VxProp $latest 'version' '')
    if (-not $lv -and (Test-VxBoardVendor $Vendor) -and $null -ne $Facts.bios.ageMonths -and [int]$Facts.bios.ageMonths -ge 18) {
        # the check ran but the vendor page was unreadable (bot protection): same offer as without a check
        return [ordered]@{ status = 'unknown'; latest = ''; latestDate = ''; current = [string]$Facts.bios.version; kind = 'usb-stick'; checkedAt = [string](Get-VxProp $o 'checkedAt' ''); ways = @('usb-stick'); ageMonths = [int]$Facts.bios.ageMonths }
    }
    $cur = [string]$Facts.bios.version
    $kind = [string](Get-VxProp $o 'method' '')
    $status = 'unknown'
    if ($lv) {
        $cmp = $null
        try { if (Test-VxBoardVendor $Vendor) { $cmp = Compare-VxBoardVersion $lv $cur } else { $cmp = Compare-VxBiosVersion $lv $cur } } catch { $cmp = $null }
        if ($null -ne $cmp) { if ([int]$cmp -gt 0) { $status = 'update-available' } else { $status = 'up-to-date' } }
    }
    $ways = @()
    if ($status -eq 'update-available') {
        if (@('windows-update', 'dell-dup', 'lenovo-package', 'hp-hpia') -contains $kind) { $ways += 'vendor-update' }
        if ($kind -eq 'usb-stick') { $ways += 'usb-stick' }
    }
    return [ordered]@{ status = $status; latest = $lv; latestDate = [string](Get-VxProp $latest 'date' ''); current = $cur; kind = $kind; checkedAt = [string](Get-VxProp $o 'checkedAt' ''); ways = $ways }
}

# All facts. Returns @{ facts (what Claude Code gets); bios (helpers for the validation) }.
function Get-VxAnalyzeFacts([string]$Goal, [string]$Text, [bool]$AllowRisky) {
    $ctx = $global:VxCtx
    $prof = Confirm-VxProfile
    $cp = Get-VxClaudeProfile $prof
    # tweaks
    $applied = New-Object System.Collections.Generic.List[string]
    $partial = New-Object System.Collections.Generic.List[string]
    $st = $ctx.State.statuses
    foreach ($id in @($st.Keys | Sort-Object)) {
        $s = [string]$st[$id]
        if ($s -eq 'applied') { $applied.Add([string]$id) } elseif ($s -eq 'partial' -or $s -eq 'custom') { $partial.Add([string]$id) }
    }
    $fc = $null
    try { $fc = Get-VxProp $ctx.State 'foreignCount' $null } catch { $fc = $null }
    # PC-Doktor (last report only, nothing is run)
    $doctor = $null
    try {
        $rep = Get-VxDoctorLast
        if ($null -ne $rep) { $doctor = @(@(Get-VxProp $rep 'areas' @()) | Where-Object { [string]$_.id -ne 'velox' } | ForEach-Object { [ordered]@{ area = [string]$_.id; grade = [string]$_.grade; summary = [string](Get-VxProp $_ 'summary' '') } }) }
    } catch { $doctor = $null }
    # network test (last result only)
    $net = $null
    try {
        $h = @(Get-VxNetHistory)
        if ($h.Count -gt 0) { $v = Get-VxProp $h[0] 'verdict'; $net = [ordered]@{ tone = [string](Get-VxProp $v 'tone' ''); text = [string](Get-VxProp $v 'text' ''); at = [string](Get-VxProp $h[0] 'at' '') } }
    } catch { $net = $null }
    # BIOS
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $bf = Get-VxBiosFacts
    $rep2 = Get-VxBiosReport $bf $data
    $sp = Get-VxBiosSettingsPlan $bf $raw $data
    # the vendor that decides the BIOS ways: the maker of the PC (Dell, HP, Lenovo, ...) or of the board (ASUS, MSI, ...), as the BIOS automation sees it
    $vendor = [string]$sp.vendor
    if (-not $vendor) { $vendor = [string]$rep2.vendor }
    $vendorName = [string]$sp.vendorName
    if (-not $vendorName) { $vendorName = [string]$bf.board.vendorName }
    $never = @(Get-VxAnalyzeNeverAuto)
    $goals = New-Object System.Collections.ArrayList
    $byItem = @{}
    foreach ($g in @($sp.goals)) { $byItem[[string]$g.item] = $g }
    $itemInfo = @{}
    foreach ($it in @($data.items)) { $itemInfo[[string]$it.id] = $it }
    foreach ($r in @($rep2.items)) {
        $id = [string]$r.id
        if (@('todo', 'unknown') -notcontains [string]$r.status) { continue }
        $it = $itemInfo[$id]
        $ways = New-Object System.Collections.ArrayList
        $vg = $byItem[$id]
        if ($null -ne $vg -and [bool]$vg.canApply) { [void]$ways.Add('wmi') }
        [void]$ways.Add('menu')
        $isNever = ($never -contains $id)
        # the more careful of the two risk notes (BIOS-Check item, vendor goal): only "safe" ever starts ticked
        $risk = [string](Get-VxProp $it 'risk' 'safe')
        if ($null -ne $vg -and [string]$vg.risk -and [string]$vg.risk -ne 'safe') { $risk = [string]$vg.risk }
        [void]$goals.Add([ordered]@{
                goal = $id; title = [string](Get-VxProp $it 'title' $id); status = [string]$r.status; risk = $risk; section = [string]$r.section
                note = [string]$r.note; neededBy = @($r.neededBy); ways = $(if ($isNever) { @() } else { $ways.ToArray() }); automatic = (-not $isNever)
            })
    }
    # VELOX 4.2: the optional goals Claude Code may pick on top (vendor-default levels only, data/bios/optional-goals.json)
    $optGoals = @()
    try { $optGoals = @(Get-VxBiosOptionalGoals $bf $rep2 $raw) } catch { $optGoals = @() }
    foreach ($og in $optGoals) {
        if (@($goals | Where-Object { [string]$_.goal -eq [string]$og.id }).Count -gt 0) { continue }
        [void]$goals.Add([ordered]@{ goal = [string]$og.id; title = [string]$og.title; status = [string]$og.status; risk = [string]$og.risk; section = 'optional'; note = [string]$og.note + ' ' + [string]$og.why; neededBy = @(); ways = @('menu'); automatic = $true; optional = $true; level = [string]$og.level; levelText = [string]$og.levelText; why = [string]$og.why })
    }
    foreach ($g in $goals) {
        if ($null -eq (Get-VxProp $g 'optional')) { $pol = Get-VxBiosGoalPolicy ([string]$g.goal); $g['optional'] = [bool]$pol.optional; $g['hintOnly'] = [bool]$pol.hintOnly }
    }
    $antiCheat = @()
    try { $antiCheat = @(Get-VxBiosAntiCheatNames $rep2 @(Get-VxAnalyzeGames)) } catch { $antiCheat = @() }
    $upd = Get-VxAnalyzeUpdateState $bf $vendor
    $pcie = $null
    try { $pi = Get-VxPcieInfo ([string](Get-VxProp $raw 'nvidiaSmiPcie' '')); if ($pi.known) { $pcie = [ordered]@{ status = [string]$pi.status; note = [string]$pi.note } } } catch { $pcie = $null }
    $biosFacts = [ordered]@{
        vendor = $vendor; vendorName = $vendorName; model = [string]$bf.board.model
        biosVersion = [string]$bf.bios.version; biosDate = [string]$bf.bios.date; biosAgeMonths = $bf.bios.ageMonths
        firmware = $bf.firmware; ramProfile = [string]$bf.ram.profile; ramConfiguredMHz = $bf.ram.configuredMHz; ramRatedMHz = $bf.ram.ratedMHz; dualChannel = $bf.ram.dualChannel
        resizableBar = [string]$bf.gpu.rebar; gpuPcieLink = $pcie; tpm = [string]$bf.tpm.state; bitlocker = [string]$bf.bitlocker.state
        cpuVendor = [string]$bf.cpu.vendor; x3d = $bf.cpu.x3d
        goals = $goals.ToArray()
        antiCheatGames = $antiCheat
        automation = [ordered]@{ vendorWmi = [bool]$sp.writable; interface = $(if ($null -ne $sp.interface) { [string]$sp.interface.name } else { $null }); passwordSet = $sp.passwordSet
            note = $(if ([bool]$sp.writable) { 'This PC can set BIOS goals itself through the vendor interface (way "wmi"); anything else is done by hand with the BIOS-Plan (way "menu").' } else { 'No automatic BIOS interface on this PC: every BIOS goal is done by hand with the BIOS-Plan (way "menu"). VELOX prepares and checks it; the last press in the BIOS stays with the user.' }) }
        update = $upd
        warnings = @(@($rep2.warnings) | ForEach-Object { [ordered]@{ id = [string]$_.id; severity = [string]$_.severity; detail = [string]$_.detail } })
    }
    $games = @(Get-VxAnalyzeGames)
    $facts = [ordered]@{
        goal = $Goal; goalName = [string](Get-VxGoalConfig $Goal).name; userText = $Text; allowRisky = $AllowRisky
        formFactor = [string]$bf.formFactor
        profile = $cp
        tweaks = [ordered]@{ appliedCount = $applied.Count; applied = $applied.ToArray(); partialOrCustom = $partial.ToArray(); foreignTweaks = $fc }
        doctor = $doctor; network = $net; games = $games; bios = $biosFacts
    }
    return @{ facts = $facts; prof = $prof; goals = $goals.ToArray(); update = $upd; vendor = $vendor; settings = $sp; games = $games; neverAuto = $never; antiCheat = $antiCheat }
}

# The hardware part of the profile without what changes every minute (uptime, free space, temp folder, startup count, power plan, gaming switches).
function Get-VxAnalyzeStableProfile($P) {
    if ($null -eq $P) { return $null }
    $h = ConvertTo-VxHashtable (ConvertFrom-VxJsonText (ConvertTo-VxJson $P))
    foreach ($k in @('uptimeHours', 'systemDriveFreeGB', 'tempMB', 'startupCount', 'power', 'gaming', 'foreignCount', 'scanned', 'lastScan')) { if ($h.ContainsKey($k)) { $h.Remove($k) } }
    return $h
}

function Get-VxAnalyzeKey($F) {
    $b = $F.facts.bios
    return [ordered]@{
        v = 1; goal = [string]$F.facts.goal; text = [string]$F.facts.userText; risky = [bool]$F.facts.allowRisky
        form = [string]$F.facts.formFactor; hw = (Get-VxAnalyzeStableProfile $F.facts.profile)
        bios = [ordered]@{ vendor = $b.vendor; model = $b.model; version = $b.biosVersion; ram = $b.ramProfile; rebar = $b.resizableBar; tpm = $b.tpm; fw = $b.firmware
            goals = @(@($b.goals) | ForEach-Object { [string]$_.goal + ':' + [string]$_.status }); update = $(if ($null -ne $b.update) { [string]$b.update.status + ':' + [string]$b.update.latest } else { '' }) }
        games = @(@($F.facts.games) | ForEach-Object { [string]$_.id }); ac = @($F.facts.bios.antiCheatGames)
    }
}

function Get-VxAnalyzeFingerprint($F) { return (Get-VxShortHash (ConvertTo-VxJson (Get-VxAnalyzeKey $F))) }

# ------------------------------------------------------------------ prompt + schema

function Get-VxAnalyzeSchema {
    $str = [ordered]@{ type = 'string' }
    $stepProps = [ordered]@{ goal = $str; way = [ordered]@{ type = 'string'; enum = @('wmi', 'menu') }; reason = $str; level = [ordered]@{ type = 'string'; enum = @('on', 'auto', 'standard', 'off', 'manual') } }
    return [ordered]@{
        type = 'object'
        properties = [ordered]@{
            summary = $str
            findings = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'
                    properties = [ordered]@{ severity = [ordered]@{ type = 'string'; enum = @('good', 'info', 'warn', 'bad') }; title = $str; detail = $str }
                    required = @('severity', 'title', 'detail'); additionalProperties = $false } }
            tweaks = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'; properties = [ordered]@{ id = $str; reason = $str }; required = @('id', 'reason'); additionalProperties = $false } }
            games = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'; properties = [ordered]@{ id = $str; reason = $str }; required = @('id', 'reason'); additionalProperties = $false } }
            bios = [ordered]@{ type = 'object'
                properties = [ordered]@{
                    steps = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'; properties = $stepProps; required = @('goal', 'way', 'reason'); additionalProperties = $false } }
                    update = [ordered]@{ type = 'object'; properties = [ordered]@{ way = [ordered]@{ type = 'string'; enum = @('vendor-update', 'usb-stick', 'none') }; reason = $str }; required = @('way', 'reason'); additionalProperties = $false }
                }
                required = @('steps', 'update'); additionalProperties = $false }
            order = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'
                    properties = [ordered]@{ step = [ordered]@{ type = 'string'; enum = @('tweaks', 'games', 'bios-settings', 'bios-menu', 'bios-update') }; why = $str }
                    required = @('step', 'why'); additionalProperties = $false } }
        }
        required = @('summary', 'findings', 'tweaks', 'games', 'bios', 'order')
        additionalProperties = $false
    }
}

function Get-VxAnalyzeRulesText {
    return @'
You are the analysis engine (KI-Analyse) inside VELOX, a Windows 10/11 tweaking tool. VELOX has READ the facts of this PC for you (hardware, tweak status, PC-Doktor, BIOS with vendor, board, version, XMP/EXPO, Resizable BAR, PCIe link, update state, detected games, network test, laptop or desktop). You have no tools and cannot run anything: you only DECIDE. Decide, for exactly this system, which catalog tweaks, which BIOS goals with which way, which game profiles, in which order and why. VELOX checks every entry of your answer and runs only what passes.

Rules:
- Tweaks: choose ONLY ids from the catalog digest below, copy them exactly. Prefer risk "safe"; "moderate" only when it clearly serves the goal. NEVER choose "risky" tweaks unless allowRisky is true. Do not choose tweaks that are already applied. Respect the profile: laptops never get "laptop-bad" tweaks; vendor-tagged tweaks only for matching hardware; on HDD no SysMain/prefetch change and no "ssd" tweaks; below 16 GB RAM no memory compression/paging changes; Ryzen X3D with two chiplets (7900X3D, 7950X3D, 9900X3D, 9950X3D) never gets power plan or core parking tweaks. Tweaks whose warning says they only help a specific problem are chosen only when the user text names that problem.
- BIOS: choose ONLY goals listed in facts.bios.goals with automatic = true, and for each ONLY a way listed in that goal's "ways". Way "wmi" = VELOX sets it itself through the vendor interface of Dell / HP / Lenovo (only when listed). Way "menu" = VELOX writes a step-by-step list with menu paths, restarts into the BIOS and checks afterwards - the user does the last press (always the case on ASUS, MSI, Gigabyte, ASRock). Never invent goals or ways. NEVER touch voltages, clocks, power limits, fan curves or RAM timings, passwords, boot order, TPM clearing, Secure Boot keys or factory defaults - those are not goals you may choose.
- Optional goals (facts.bios.goals with optional = true, e.g. PBO "Auto", fan profile "Standard", C-States "Auto", PCIe "Auto", plus XMP/EXPO profile 1 and Resizable BAR with Above 4G Decoding): you MAY choose them in addition and VELOX pre-ticks them, but ONLY at the vendor level "Auto", "Standard" or "on" - set step.level to "on", "auto" or "standard". Choose one only when it fits THIS PC and say why from the facts (CPU, RAM at base speed, GPU, board). Never choose goals marked hintOnly. If Secure Boot or TPM is needed by a game with anti-cheat (facts.bios.antiCheatGames), choose "on" for them, never "off".
- NEVER, in any answer: manual voltages (CPU, SoC, RAM), manual multipliers or clocks, Curve Optimizer values, RAM timings or RAM voltage, power limits above the vendor values, load-line calibration, own fan curves, and switching Secure Boot or TPM off. These are not goals you may choose and VELOX throws them away.
- BIOS update: bios.update.way = "vendor-update" only when facts.bios.update.ways contains it (Dell / HP / Lenovo / Windows Update, the vendor's own way), "usb-stick" only when facts.bios.update.ways contains it (VELOX prepares the stick, the user flashes in the BIOS), otherwise "none". A BIOS update is only worth it for a real reason (an old version with a fix that matters here, or a newer version found); say the reason.
- Games: choose ids ONLY from facts.games, each with a profile VELOX applies automatically; only games the user plays or mentions.
- order: the sequence of the steps you propose, each with a short why. Use only: tweaks, games, bios-settings (wmi goals), bios-menu (menu goals), bios-update. Leave out steps you do not propose.
- Every reason, finding and summary is in simple German, addressing the user as "du", short (one or two sentences), explained from THIS PC's facts (name the hardware, the BIOS version, the vendor). No jargon without a few words of explanation.
- Be honest: if the PC is already well set up, propose little or nothing and say so. Never promise FPS numbers.
- Findings: notable observations (severity good, info, warn, bad), at most 8. Never tell the user to disable security features as a fix.
- Answer only with the JSON object of the output schema, nothing before or after it.
'@
}

function Get-VxAnalyzeUserContent($Facts) {
    return ("Here are the facts of my PC and what I want. Decide the plan for my system.`n`n" + (ConvertTo-VxJson $Facts))
}

# ------------------------------------------------------------------ the model (or the Testmodus)

# Testmodus without a fake CLI: a believable answer built from the local advisor and the facts (flagged simulated).
function Get-VxAnalyzeSimAnswer($A, [string]$Goal, [string]$Text, [bool]$AllowRisky) {
    $prof = $A.prof
    $extra = @(Get-VxTextTags $Text)
    $rec = @(Get-VxRecommended $Goal $prof $extra @(Get-VxFindings $prof $Goal -All))
    $tw = @()
    foreach ($r in @($rec | Select-Object -First 12)) { $tw += [ordered]@{ id = [string]$r.tweak.id; reason = ([string]$r.tweak.desc) } }
    $gm = @()
    foreach ($g in @($A.games | Select-Object -First 2)) { $gm += [ordered]@{ id = [string]$g.id; reason = ('Für ' + [string]$g.name + ' legt VELOX das automatische Profil an – es nimmt nur Dinge, die sich zurücknehmen lassen.') } }
    $steps = @()
    $order = @()
    $hasWmi = $false; $hasMenu = $false
    foreach ($g in @($A.goals)) {
        if (-not [bool]$g.automatic -or @($g.ways).Count -eq 0) { continue }
        if ([string]$g.risk -eq 'risky' -or [bool](Get-VxProp $g 'hintOnly' $false)) { continue }
        $way = 'menu'
        if (@($g.ways) -contains 'wmi') { $way = 'wmi'; $hasWmi = $true } else { $hasMenu = $true }
        $lv = 'on'
        if ([bool](Get-VxProp $g 'optional' $false) -and [string](Get-VxProp $g 'level' '')) { $lv = [string]$g.level }
        # the reason only: the UI shows the title (and the level) beside it - a reason that repeats them reads "Titel: Titel: ..." (fixed in 4.2.3)
        $rs = [string]$g.note
        if ([bool](Get-VxProp $g 'optional' $false) -and [string](Get-VxProp $g 'why' '')) { $rs = (Get-VxPlanFirstSentence ([string]$g.why)) }
        if (-not $rs) { $rs = (Get-VxPlanFirstSentence ([string](Get-VxProp $g 'why' ''))) }
        $steps += [ordered]@{ goal = [string]$g.goal; way = $way; level = $lv; reason = $rs }
        if ($steps.Count -ge 7) { break }
    }
    $upd = [ordered]@{ way = 'none'; reason = 'Es gibt keine neuere BIOS-Version, die sich lohnt.' }
    $uw = $null
    if ($null -ne $A.update) { $uw = @($A.update.ways) }
    if ($null -ne $uw -and $uw.Count -gt 0) {
        if ([string]$A.update.latest) { $upd = [ordered]@{ way = [string]$uw[0]; reason = ('Die Version ' + [string]$A.update.latest + ' ist neuer als deine ' + [string]$A.update.current + '.') } }
        else { $upd = [ordered]@{ way = [string]$uw[0]; reason = ('Dein BIOS ' + [string]$A.update.current + ' ist ' + [string]$A.update.ageMonths + ' Monate alt. Lade die neueste Datei im Browser herunter – VELOX sieht sie im Download-Ordner und bereitet den Stick vor.') } }
    }
    if ($tw.Count -gt 0) { $order += [ordered]@{ step = 'tweaks'; why = 'Zuerst die Windows-Einstellungen: sie lassen sich jederzeit zurücknehmen.' } }
    if ($gm.Count -gt 0) { $order += [ordered]@{ step = 'games'; why = 'Danach die Spiel-Profile.' } }
    if ($hasWmi) { $order += [ordered]@{ step = 'bios-settings'; why = 'Dann das BIOS: VELOX setzt es über die Herstellerschnittstelle, wirksam nach dem Neustart.' } }
    if ($hasMenu) { $order += [ordered]@{ step = 'bios-menu'; why = 'Was VELOX im BIOS nicht selbst setzen kann, bekommst du als Liste mit Menüpfaden.' } }
    if ([string]$upd.way -ne 'none') { $order += [ordered]@{ step = 'bios-update'; why = 'Das BIOS-Update zuletzt – es braucht Zeit und ein Netzteil.' } }
    $vn = [string]$A.facts.bios.vendorName
    $sum = ('Im Testmodus simuliert: VELOX hat deinen PC ({0}) gelesen und schlägt {1} Windows-Einstellungen, {2} BIOS-Schritte und {3} Spiel-Profile vor.' -f $vn, $tw.Count, $steps.Count, $gm.Count)
    return @{ parsed = [ordered]@{ summary = $sum; findings = @([ordered]@{ severity = 'info'; title = ('Mainboard: ' + $vn + ' ' + [string]$A.facts.bios.model); detail = ('BIOS-Version ' + [string]$A.facts.bios.biosVersion + '.') }); tweaks = $tw; games = $gm
            bios = [ordered]@{ steps = $steps; update = $upd }; order = $order }
        provider = 'claude-code'; model = 'Testmodus'; usage = $null; simulated = $true }
}

function Invoke-VxAnalyzeModel($A, [string]$Goal, [string]$Text, [bool]$AllowRisky) {
    $ctx = $global:VxCtx
    $cli = Find-VxClaudeCli
    if ($null -eq $cli) {
        if ($null -ne (Get-VxSimClaudeCode)) { return (Get-VxAnalyzeSimAnswer $A $Goal $Text $AllowRisky) }
        throw (Get-VxClaudeCliMissingText)
    }
    $system = (Get-VxAnalyzeRulesText)
    $digest = Get-VxCatalogDigest
    $user = Get-VxAnalyzeUserContent $A.facts
    Write-VxLog 'info' 'Nur Hardware-, BIOS- und Status-Daten gehen an Claude Code – keine Namen, keine Dateien, und Claude Code bekommt keine Werkzeuge.'
    return (Invoke-VxAiStructuredClaudeCode $system $digest $user (Get-VxAnalyzeSchema) 'Claude Code ({0}) analysiert deinen PC – meist 30–90 Sekunden')
}

# The plan's label (the Verlauf shows it): the wish in the user's words, else "Analyse".
function Get-VxAnalyzePlanLabel([string]$Text) {
    $w = ([string]$Text -replace '\s+', ' ').Trim()
    if (-not $w) { return 'Claude Code: Analyse' }
    if ($w.Length -gt 36) { $w = $w.Substring(0, 35) + '…' }
    return ('Claude Code: „' + $w + '“')
}

# ------------------------------------------------------------------ validation

function Get-VxAnalyzeWayLabel([string]$Way) {
    switch ($Way) {
        'wmi' { return 'VELOX setzt es selbst (Herstellerschnittstelle)' }
        'menu' { return 'Liste mit Menüpfaden – den letzten Druck im BIOS machst du' }
        'vendor-update' { return 'Update über den Weg des Herstellers' }
        'usb-stick' { return 'USB-Stick – geflasht wird im BIOS von dir' }
    }
    return $Way
}

# A reason that starts with the title of its own step ("RAM-Profil an (XMP / EXPO): Laut ...") - the model (and the Testmodus answer up to
# 4.2.2) wrote it that way, and every UI line puts the title in front itself, so the page read "Titel: Titel: ...". The title (and a
# trailing "Stufe: <level>." that the UI also shows on its own) is cut off here, once, for every consumer of the analysis.
function Remove-VxReasonEcho([string]$Reason, [string]$Title, [string]$LevelText = '') {
    $r = ([string]$Reason).Trim()
    $t = ([string]$Title).Trim()
    for ($i = 0; $i -lt 2 -and $t; $i++) {
        if ($r.Length -gt $t.Length -and $r.StartsWith($t, [StringComparison]::OrdinalIgnoreCase)) {
            $rest = $r.Substring($t.Length)
            $m = [regex]::Match($rest, '^\s*[:\u2013\u2014-]\s*')
            if ($m.Success) { $r = $rest.Substring($m.Length).Trim() } else { break }
        } else { break }
    }
    $lt = ([string]$LevelText).Trim()
    if ($lt) {
        foreach ($tail in @((' Stufe: ' + $lt + '.'), (' Stufe: ' + $lt), (' (Stufe: ' + $lt + ')'))) {
            if ($r.Length -gt $tail.Length -and $r.EndsWith($tail, [StringComparison]::OrdinalIgnoreCase)) { $r = $r.Substring(0, $r.Length - $tail.Length).Trim(); break }
        }
    }
    if ($r.Length -gt 0) { $r = $r.Substring(0, 1).ToUpperInvariant() + $r.Substring(1) }
    return $r
}

function Get-VxAnalyzeClip([string]$Text, [int]$Max = 400) {
    $t = ([string]$Text -replace '[\x00-\x08\x0B\x0C\x0E-\x1F<>]', ' ').Trim()
    if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max - 1) + '…' }
    return $t
}

# The model's answer -> the analysis the UI shows. Everything that does not pass is listed in dropped (with the reason) and never runs.
function ConvertTo-VxAnalysisResult($Parsed, $A, $Model, [string]$Goal, [string]$Text, [bool]$AllowRisky) {
    if ($null -eq $Parsed -or -not (Test-VxProp $Parsed 'tweaks')) { throw 'Claude Code hat keine gültige Analyse geliefert (kein lesbares JSON).' }
    $dropped = New-Object System.Collections.ArrayList
    $drop = { param($kind, $id, $why) [void]$dropped.Add([ordered]@{ kind = $kind; id = [string]$id; reason = $why }) }
    $prof = $A.prof
    # ---- tweaks: the same filter as every KI plan
    $sel = Select-VxClaudePlan (Get-VxProp $Parsed 'tweaks' @()) $AllowRisky $prof
    foreach ($d in @($sel.dropped)) { & $drop 'tweak' ($d -replace ' \(.*$', '') $d }
    $tweaks = @($sel.plan | ForEach-Object { [ordered]@{ id = [string]$_.id; reason = (Get-VxAnalyzeClip $_.reason); priority = [int]$_.priority } })
    # ---- games: only detected ones, only the automatic profile
    $games = New-Object System.Collections.ArrayList
    $seenG = @{}
    foreach ($g in @(Get-VxProp $Parsed 'games' @())) {
        $gid = [string](Get-VxProp $g 'id' '')
        $known = @($A.games | Where-Object { [string]$_.id -eq $gid })
        if ($known.Count -eq 0) { & $drop 'game' $gid 'Dieses Spiel hat VELOX auf deinem PC nicht erkannt.'; continue }
        if ($seenG.ContainsKey($gid)) { continue }
        $seenG[$gid] = $true
        [void]$games.Add([ordered]@{ id = $gid; name = [string]$known[0].name; level = 'auto'; reason = (Get-VxAnalyzeClip (Remove-VxReasonEcho ([string](Get-VxProp $g 'reason' '')) ([string]$known[0].name))) })
    }
    # ---- BIOS goals
    $steps = New-Object System.Collections.ArrayList
    $seenB = @{}
    $byGoal = @{}
    foreach ($g in @($A.goals)) { $byGoal[[string]$g.goal] = $g }
    foreach ($s in @(Get-VxProp (Get-VxProp $Parsed 'bios') 'steps' @())) {
        $gid = [string](Get-VxProp $s 'goal' '')
        $way = [string](Get-VxProp $s 'way' '')
        if ($seenB.ContainsKey($gid)) { continue }
        $lvl = [string](Get-VxProp $s 'level' '')
        if (@($A.neverAuto) -contains $gid) { & $drop 'bios' $gid 'Spannungen, Takte, Leistungsgrenzen, Lüfter und RAM-Timings fasst VELOX nie automatisch an.'; continue }
        $manualWhy = Test-VxBiosManualGoal $gid $lvl
        if ($manualWhy) { & $drop 'bios' $gid ('Das fasst VELOX nie automatisch an. ' + $manualWhy); continue }
        $offWhy = Test-VxBiosSwitchOff $gid $lvl @($A.antiCheat)
        if ($offWhy) { & $drop 'bios' $gid $offWhy; continue }
        if ($lvl -and @((Get-VxBiosOptionalData).levels) -notcontains $lvl.ToLowerInvariant()) { & $drop 'bios' $gid ('Die Stufe „' + $lvl + '“ setzt VELOX nicht automatisch – nur Auto, Standard oder an. Abschalten oder eigene Werte gibt es nie automatisch.'); continue }
        if (-not $byGoal.ContainsKey($gid)) { & $drop 'bios' $gid 'Dieses BIOS-Ziel gibt es für deinen PC nicht (oder es ist schon erledigt).'; continue }
        $g = $byGoal[$gid]
        if (@($g.ways) -notcontains $way) { & $drop 'bios' $gid ('Den Weg „' + $way + '“ gibt es für dieses Ziel auf deinem PC nicht.'); continue }
        $seenB[$gid] = $true
        $risk = [string]$g.risk
        # only safe goals start ticked; a moderate one needs the user's own tick - except the vendor-default optional goals (XMP/EXPO profile 1, Resizable BAR, PBO Auto ...)
        # and Secure Boot / TPM switched ON because a game's anti-cheat needs them. Hint-only goals are never ticked.
        $pol = Get-VxBiosGoalPolicy $gid
        $pre = ($risk -eq 'safe')
        if ([bool]$pol.standard) { $pre = $true }
        if ([bool]$pol.whenNeeded -and @($g.neededBy).Count -gt 0) { $pre = $true }
        if ([bool]$pol.hintOnly) { $pre = $false }
        $opt = ([bool](Get-VxProp $g 'optional' $false))
        [void]$steps.Add([ordered]@{ goal = $gid; title = [string]$g.title; way = $way; wayLabel = (Get-VxAnalyzeWayLabel $way); reason = (Get-VxAnalyzeClip (Remove-VxReasonEcho ([string](Get-VxProp $s 'reason' '')) ([string]$g.title) ([string](Get-VxProp $g 'levelText' '')))); risk = $risk
                preselected = $pre; auto = ($way -eq 'wmi'); neededBy = @($g.neededBy); optional = $opt; section = [string]$g.section; level = $(if ($lvl) { $lvl.ToLowerInvariant() } else { 'on' }); levelText = [string](Get-VxProp $g 'levelText' '') })
    }
    # ---- BIOS update
    $update = $null
    $uo = Get-VxProp (Get-VxProp $Parsed 'bios') 'update'
    $uway = [string](Get-VxProp $uo 'way' 'none')
    if ($uway -ne 'none') {
        if ($null -ne $A.update -and @($A.update.ways) -contains $uway) {
            $update = [ordered]@{ way = $uway; wayLabel = (Get-VxAnalyzeWayLabel $uway); reason = (Get-VxAnalyzeClip (Get-VxProp $uo 'reason' '')); current = [string]$A.update.current; latest = [string]$A.update.latest; unknownLatest = (-not [string]$A.update.latest)
                preselected = $false; auto = ($uway -eq 'vendor-update'); needsAck = $true }
        } else { & $drop 'update' $uway 'Diesen Update-Weg gibt es für deinen PC nicht (oder es gibt keine neuere Version).' }
    }
    # ---- the plan the Plan-Motor would run for the Windows part (tweaks + game profiles) -> its preview, in the same words as every plan
    $items = @()
    foreach ($t in $tweaks) { $items += [ordered]@{ kind = 'tweak'; id = [string]$t.id; op = 'on' } }
    foreach ($g in $games) { $items += [ordered]@{ kind = 'gamecfg'; id = [string]$g.id; level = 'auto' } }
    $planObj = [ordered]@{ v = 1; source = 'ai'; label = (Get-VxAnalyzePlanLabel $Text); ref = (Get-VxAnalyzeClip $Text 120); items = $items; options = [ordered]@{ allowRisky = $AllowRisky; restorePoint = 'policy'; confirmOptIn = $false; measure = $true; autopilot = $false } }
    $pv = ConvertTo-VxPlanPreview $planObj
    # a game profile the Plan-Motor cannot run on this PC is dropped too
    $gameOk = @{}
    foreach ($x in @($pv.extras)) { if ([string]$x.kind -eq 'gamecfg') { $gameOk[[string]$x.id] = $true } }
    foreach ($x in @($pv.done)) { if ([string](Get-VxProp $x 'kind' '') -eq 'gamecfg') { $gameOk[[string]$x.id] = $true } }
    $games2 = New-Object System.Collections.ArrayList
    foreach ($g in $games) { if ($gameOk.ContainsKey([string]$g.id)) { [void]$games2.Add($g) } else { & $drop 'game' ([string]$g.id) 'Dieses Spiel-Profil lässt sich auf deinem PC gerade nicht anlegen.' } }
    # ---- order: only what is really in the plan, Claude Code's sequence first, then the default sequence
    $have = @{ tweaks = ($tweaks.Count -gt 0); games = ($games2.Count -gt 0); 'bios-settings' = (@($steps | Where-Object { $_.way -eq 'wmi' }).Count -gt 0); 'bios-menu' = (@($steps | Where-Object { $_.way -eq 'menu' }).Count -gt 0); 'bios-update' = ($null -ne $update) }
    $order = New-Object System.Collections.ArrayList
    $used = @{}
    foreach ($o in @(Get-VxProp $Parsed 'order' @())) {
        $k = [string](Get-VxProp $o 'step' '')
        if (-not $have.ContainsKey($k) -or -not $have[$k] -or $used.ContainsKey($k)) { continue }
        $used[$k] = $true
        [void]$order.Add([ordered]@{ step = $k; why = (Get-VxAnalyzeClip (Get-VxProp $o 'why' '') 300) })
    }
    foreach ($k in @('tweaks', 'games', 'bios-settings', 'bios-menu', 'bios-update')) { if ($have[$k] -and -not $used.ContainsKey($k)) { [void]$order.Add([ordered]@{ step = $k; why = '' }) } }
    # ---- findings + score (the local advisor's view of the plan, like every KI result)
    $findings = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($f in @(Get-VxProp $Parsed 'findings' @())) {
        $title = ([string](Get-VxProp $f 'title')).Trim()
        if (-not $title) { continue }
        $i++
        $sev = [string](Get-VxProp $f 'severity')
        if (@('good', 'info', 'warn', 'bad') -notcontains $sev) { $sev = 'info' }
        [void]$findings.Add([ordered]@{ id = ('analyse-' + $i); severity = $sev; title = (Get-VxAnalyzeClip $title 120); detail = (Get-VxAnalyzeClip (Get-VxProp $f 'detail' '')); fix = $null })
        if ($i -ge 8) { break }
    }
    $localFindings = @(Get-VxFindings $prof $Goal)
    $rec = @(Get-VxRecommended $Goal $prof @(Get-VxTextTags $Text) @(Get-VxFindings $prof $Goal -All))
    $sc = Get-VxAdvisorScore $rec $localFindings @($tweaks | ForEach-Object { $_.id })
    $summary = (Get-VxAnalyzeClip (Get-VxProp $Parsed 'summary' '') 600)
    if (-not $summary) { $summary = 'Claude Code hat deinen PC analysiert.' }
    foreach ($d in $dropped) { Write-VxLog 'warn' ('Vorschlag verworfen: {0} ({1})' -f $d.id, $d.reason) }
    $b = $A.facts.bios
    return [ordered]@{
        id = ('an-' + (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)); at = (Get-VxNowIso); goal = $Goal; text = $Text; allowRisky = $AllowRisky
        provider = 'claude-code'; engine = 'claude-code'; model = [string]$Model.model; usage = $Model.usage; simulated = [bool](Get-VxProp $Model 'simulated' $false)
        summary = $summary; findings = $findings.ToArray(); score = $sc.score; scoreAfter = $sc.scoreAfter
        tweaks = $tweaks; games = $games2.ToArray()
        bios = [ordered]@{ vendor = [string]$b.vendor; vendorName = [string]$b.vendorName; model = [string]$b.model; version = [string]$b.biosVersion; wmi = [bool]$b.automation.vendorWmi
            lastPress = (Test-VxBoardVendor ([string]$b.vendor)); steps = $steps.ToArray(); update = $update; passwordSet = $b.automation.passwordSet; bitlocker = [string]$b.bitlocker }
        order = $order.ToArray(); preview = $pv; dropped = $dropped.ToArray()
        counts = [ordered]@{ tweaks = $tweaks.Count; games = $games2.Count; bios = $steps.Count; biosAuto = @($steps | Where-Object { $_.auto }).Count; update = $(if ($null -ne $update) { 1 } else { 0 }) }
        read = [ordered]@{ hardware = $true; tweakStatus = $true; foreign = ($null -ne $A.facts.tweaks.foreignTweaks); doctor = ($null -ne $A.facts.doctor); bios = $true; update = ($null -ne $A.update); games = @($A.games).Count; network = ($null -ne $A.facts.network); formFactor = [string]$A.facts.formFactor }
    }
}

# ------------------------------------------------------------------ job: ai-analyze

function Invoke-VxAiAnalyzeJob($Params) {
    $goal = [string](Get-VxProp $Params 'goal' '')
    $auto = [bool](Get-VxProp $Params 'auto' $false)
    $force = [bool](Get-VxProp $Params 'force' $false)
    $text = [string](Get-VxProp $Params 'text' '')
    if ($text.Length -gt 600) { $text = $text.Substring(0, 600) }
    $allowRisky = [bool](Get-VxProp $Params 'allowRisky' $false)
    Set-VxProgress 0.03 'Lese deinen PC – nur lesend ...'
    $prof0 = Confirm-VxProfile
    if (@('gaming', 'competitive', 'balanced', 'privacy', 'laptop', 'streaming', 'fivem') -notcontains $goal) {
        $goal = 'gaming'
        if ($auto -and (Test-VxIsLaptop $prof0)) { $goal = 'laptop' }
    }
    $A = Get-VxAnalyzeFacts $goal $text $allowRisky
    $fp = Get-VxAnalyzeFingerprint $A
    Test-VxCancel
    if (-not $force) {
        $st = Get-VxAnalysisReadStore
        if ($null -ne $st -and [string](Get-VxProp $st 'fingerprint' '') -eq $fp -and $null -ne (Get-VxProp $st 'result')) {
            Write-VxLog 'ok' 'Die Analyse von eben passt noch zu deinem PC – VELOX benutzt sie weiter.'
            Set-VxProgress 1 'Fertig'
            $res = ConvertTo-VxHashtable (Get-VxProp $st 'result')
            $res['cached'] = $true
            return $res
        }
    }
    Set-VxProgress 0.55 'Claude Code bekommt die Fakten ...'
    $m = Invoke-VxAnalyzeModel $A $goal $text $allowRisky
    Set-VxProgress 0.94 'Prüfe jeden Vorschlag ...'
    $res = ConvertTo-VxAnalysisResult $m.parsed $A $m $goal $text $allowRisky
    $res['fingerprint'] = $fp
    $res['cached'] = $false
    $res['auto'] = $auto
    try { Write-VxJsonFile -Path (Get-VxAnalysisFile) -InputObject ([ordered]@{ version = 1; fingerprint = $fp; at = (Get-VxNowIso); result = $res }) } catch { Write-VxFileLog 'warn' ('KI-Analyse nicht gespeichert: ' + $_.Exception.Message) }
    Write-VxLog 'ok' ('Claude Code hat deinen PC analysiert: {0} Tweaks, {1} BIOS-Schritte, {2} Spiel-Profile.' -f $res.counts.tweaks, $res.counts.bios, $res.counts.games)
    Set-VxProgress 1 'Fertig'
    return $res
}

# ------------------------------------------------------------------ job: ai-analyze-apply

# { id (the analysis), tweaks:[ids], games:[ids], bios:[goal ids], update:bool, updateAck:bool, password? }. Only what the stored analysis
# contains AND the user ticked runs; the order is the analysis' order for what VELOX executes (tweaks, games, BIOS settings).
function Invoke-VxAiAnalyzeApplyJob($Params) {
    $ctx = $global:VxCtx
    $password = [string](Get-VxProp $Params 'password' '')
    try { if ($Params -is [System.Collections.IDictionary] -and $Params.Contains('password')) { $Params['password'] = $null } } catch { $null = $_ }
    $st = Get-VxAnalysisReadStore
    $an = $null
    if ($null -ne $st) { $an = Get-VxProp $st 'result' }
    if ($null -eq $an -or [string](Get-VxProp $an 'id' '') -ne [string](Get-VxProp $Params 'id' '')) { throw 'Diese Analyse gibt es nicht mehr. Starte die Analyse noch einmal.' }
    $wantT = @(@(Get-VxProp $Params 'tweaks' @()) | ForEach-Object { [string]$_ })
    $wantG = @(@(Get-VxProp $Params 'games' @()) | ForEach-Object { [string]$_ })
    $wantB = @(@(Get-VxProp $Params 'bios' @()) | ForEach-Object { [string]$_ })
    $wantU = [bool](Get-VxProp $Params 'update' $false)
    $ack = [bool](Get-VxProp $Params 'updateAck' $false)
    $tweaks = @(@($an.tweaks) | Where-Object { $wantT -contains [string]$_.id })
    $games = @(@($an.games) | Where-Object { $wantG -contains [string]$_.id })
    $bios = @(@($an.bios.steps) | Where-Object { $wantB -contains [string]$_.goal })
    $wmi = @($bios | Where-Object { [string]$_.way -eq 'wmi' })
    $menu = @($bios | Where-Object { [string]$_.way -eq 'menu' })
    $upd = $null
    if ($wantU -and $null -ne $an.bios.update) { $upd = $an.bios.update }
    if ($null -ne $upd -and (-not $ack -or [string]$upd.way -ne 'vendor-update')) { $upd = $null }
    if ($tweaks.Count + $games.Count + $bios.Count -eq 0 -and $null -eq $upd) { throw 'Es wurde nichts ausgewählt.' }
    # a BIOS password is asked for BEFORE anything runs: nothing is half-done because of it
    if ($wmi.Count -gt 0) {
        $data = Import-VxBiosData
        $bf = Get-VxBiosFacts -NoGames
        $sp = Get-VxBiosSettingsPlan $bf (Get-VxBiosRaw) $data
        if ($sp.passwordSet -eq $true -and -not $password) {
            Set-VxProgress 1 'BIOS-Passwort nötig'
            return [ordered]@{ ok = $false; needsPassword = $true; message = 'Dein BIOS ist mit einem Passwort geschützt. VELOX fragt danach, speichert es aber nirgends.'; analysisId = [string]$an.id }
        }
    }
    $report = [ordered]@{ ok = $true; analysisId = [string]$an.id; plan = $null; bios = $null; update = $null; watching = @(); next = @(); steps = @(); undo = [ordered]@{ runId = $null; biosBackupId = $null } }
    $order = @(@($an.order) | ForEach-Object { [string]$_.step })
    foreach ($k in @('tweaks', 'games', 'bios-settings', 'bios-menu', 'bios-update')) { if ($order -notcontains $k) { $order += $k } }
    $planDone = $false
    $nSteps = [math]::Max(1, $order.Count)
    $i = 0
    foreach ($k in $order) {
        Test-VxCancel
        $i++
        Set-VxProgressRange (0.02 + 0.94 * (($i - 1) / $nSteps)) (0.02 + 0.94 * ($i / $nSteps))
        try {
            switch ($k) {
                { $_ -eq 'tweaks' -or $_ -eq 'games' } {
                    if ($planDone) { break }
                    $planDone = $true
                    if ($tweaks.Count + $games.Count -eq 0) { break }
                    $items = @()
                    foreach ($t in $tweaks) { $items += [ordered]@{ kind = 'tweak'; id = [string]$t.id; op = 'on' } }
                    foreach ($g in $games) { $items += [ordered]@{ kind = 'gamecfg'; id = [string]$g.id; level = 'auto' } }
                    $plan = [ordered]@{ v = 1; source = 'ai'; label = (Get-VxAnalyzePlanLabel ([string]$an.text)); ref = (Get-VxAnalyzeClip ([string]$an.text) 120); items = $items; options = [ordered]@{ allowRisky = [bool]$an.allowRisky; restorePoint = 'policy'; confirmOptIn = $false; measure = $true; autopilot = $false } }
                    Write-VxLog 'info' ('Windows-Teil: {0} Anpassungen, {1} Spiel-Profile ...' -f $tweaks.Count, $games.Count)
                    $r = Invoke-VxPlanApplyJob ([pscustomobject]@{ plan = $plan })
                    $report.plan = $r
                    $report.undo.runId = [string]$r.runId
                    $report.steps += [ordered]@{ step = 'tweaks'; ok = ([int]$r.counts.failed -eq 0); text = ('{0} Anpassungen und {1} Spiel-Profile angewendet.' -f [int]$r.counts.on, [int]$r.counts.extras) }
                }
                'bios-settings' {
                    if ($wmi.Count -eq 0) { break }
                    Write-VxLog 'info' ('BIOS: {0} Einstellung(en) über die Herstellerschnittstelle ...' -f $wmi.Count)
                    $r = Invoke-VxBiosSettingsApplyJob ([pscustomobject]@{ goals = @($wmi | ForEach-Object { [string]$_.goal }); confirm = $true; password = $password; suspendBitLocker = $true })
                    $password = ''
                    $report.bios = $r
                    if ($r.backupId) { $report.undo.biosBackupId = [string]$r.backupId }
                    $report.steps += [ordered]@{ step = 'bios-settings'; ok = [bool]$r.ok; text = $(if ([bool]$r.ok) { 'BIOS-Einstellungen gesetzt – wirksam nach dem Neustart.' } else { 'Das BIOS hat nichts übernommen.' }) }
                }
                'bios-menu' {
                    if ($menu.Count -eq 0) { break }
                    $w = @(Add-VxBiosPlanWatch @($menu | ForEach-Object { [string]$_.goal }))
                    $report.watching = $w
                    $report.steps += [ordered]@{ step = 'bios-menu'; ok = $true; text = ('{0} BIOS-Punkt(e) für deine Liste vorgemerkt – nach dem Neustart prüft VELOX, was jetzt gilt.' -f $menu.Count) }
                }
                'bios-update' {
                    if ($null -eq $upd) { break }
                    $of = Get-VxBiosUpdateOfferFile
                    $offer = $null
                    if ([IO.File]::Exists($of)) { $offer = Read-VxJsonFile $of }
                    if ($null -eq $offer) { $report.steps += [ordered]@{ step = 'bios-update'; ok = $false; text = 'Es liegt kein geprüftes Update-Angebot vor – prüfe unter BIOS › BIOS-Update noch einmal.' }; break }
                    $r = Invoke-VxBiosUpdateApplyJob ([pscustomobject]@{ confirm = $true; acknowledged = $true; token = [string]$offer.token; password = '' })
                    $report.update = $r
                    $report.steps += [ordered]@{ step = 'bios-update'; ok = [bool]$r.ok; text = [string]$r.message }
                }
            }
        } finally { Clear-VxProgressRange }
    }
    # what VELOX prepared and what stays with the user
    $nx = New-Object System.Collections.ArrayList
    if ($menu.Count -gt 0 -or ($wmi.Count -gt 0 -and $null -ne $report.bios -and -not [bool]$report.bios.ok)) {
        [void]$nx.Add([ordered]@{ id = 'bios-plan'; title = 'Neustart ins BIOS mit deiner Liste'; text = 'Auf der BIOS-Seite steht deine Liste mit Menüpfaden. Ein Klick startet den Neustart ins BIOS – den letzten Druck dort machst du.'; page = 'bios' })
    }
    if ($wmi.Count -gt 0 -and $null -ne $report.bios -and [bool]$report.bios.ok) {
        [void]$nx.Add([ordered]@{ id = 'restart'; title = 'PC neu starten'; text = 'Die BIOS-Einstellungen wirken erst nach einem Neustart. VELOX prüft danach selbst, was jetzt gilt.'; page = 'bios' })
    }
    if ($null -ne $an.bios.update -and ($null -eq $upd) -and [string]$an.bios.update.way -eq 'usb-stick') {
        [void]$nx.Add([ordered]@{ id = 'usb-stick'; title = 'USB-Stick für das BIOS-Update vorbereiten'; text = 'Du wählst den Stick, VELOX lädt und prüft die Datei, legt sie darauf und startet den Neustart ins BIOS. Geflasht wird im BIOS von dir.'; page = 'bios' })
    } elseif ($null -ne $an.bios.update -and $null -eq $upd -and [string]$an.bios.update.way -eq 'vendor-update') {
        [void]$nx.Add([ordered]@{ id = 'bios-update'; title = 'BIOS-Update starten'; text = 'Das BIOS-Update brauchte noch dein ausdrückliches Ja (Netzteil dran, nichts ausschalten). Du startest es unter BIOS › BIOS-Update.'; page = 'bios-update' })
    }
    $report.next = $nx.ToArray()
    $report.ok = (@($report.steps | Where-Object { -not $_.ok }).Count -eq 0)
    Write-VxFileLog 'info' ("KI-Analyse angewendet: {0} Schritte, {1} Hinweise" -f @($report.steps).Count, $nx.Count)
    Set-VxProgress 1 'Fertig'
    return $report
}

# ------------------------------------------------------------------ API

# GET /api/ai/analysis -> { stored: bool, current: bool, at, result } - reads the stored analysis; never starts Claude Code.
function Invoke-VxAnalyzeApi($Context, [string]$Method, [string]$Path) {
    if ($Method -ne 'GET' -or $Path -ne '/api/ai/analysis') { return $false }
    $st = Get-VxAnalysisReadStore
    if ($null -eq $st -or $null -eq (Get-VxProp $st 'result')) { Send-VxJson $Context 200 ([ordered]@{ stored = $false; result = $null; at = $null }); return $true }
    Send-VxJson $Context 200 ([ordered]@{ stored = $true; at = [string](Get-VxProp $st 'at' ''); fingerprint = [string](Get-VxProp $st 'fingerprint' ''); result = (Get-VxProp $st 'result') })
    return $true
}
