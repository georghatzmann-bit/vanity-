# VELOX - core/Setup.ps1
# Einrichtungs-Assistent (first-start wizard, ui/js/pages/setup.js): the usage goals it offers
# (data/setup/goals.json) and the route GET /api/setup/info. The wizard itself runs in the UI on top of the
# existing building blocks (scan profile, games-detect, presets, themes, KI providers, the apply job); what
# is stored is settings.setup = { done, skipped, at, goal, version } (core/Common.ps1 Merge-VxSetupSettings).
#
#   Get-VxSetupGoals               the goals of data/setup/goals.json (a goal whose preset is unknown is dropped)
#   Get-VxSetupGoalPresetKey       preset key of a goal id (+ the FiveM module when asked and the goal allows it)
#   Invoke-VxSetupApi              GET /api/setup/info -> { goals, setup }
# Only function definitions.

function Get-VxSetupDataFile {
    $ctx = $global:VxCtx
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.DataDir, 'setup'), 'goals.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'setup'), 'goals.json') }
    return $f
}

function Get-VxSetupGoals {
    $f = Get-VxSetupDataFile
    $out = New-Object System.Collections.ArrayList
    if (-not [IO.File]::Exists($f)) { return @() }
    $doc = $null
    try { $doc = Read-VxJsonFile $f } catch { Write-VxFileLog 'warn' ('Einrichtung: goals.json unlesbar: ' + $_.Exception.Message); return @() }
    foreach ($g in @(Get-VxProp $doc 'goals' @())) {
        $id = [string](Get-VxProp $g 'id' '')
        if ((Get-VxSetupGoalIds) -cnotcontains $id) { continue }
        $key = [string](Get-VxProp $g 'preset' '')
        if ($null -eq (ConvertTo-VxPresetKey $key)) { continue }
        [void]$out.Add([ordered]@{
                id = $id; name = [string](Get-VxProp $g 'name' $id); tagline = [string](Get-VxProp $g 'tagline' ''); desc = [string](Get-VxProp $g 'desc' '')
                icon = [string](Get-VxProp $g 'icon' 'stack'); preset = $key; fivemAddon = [bool](Get-VxProp $g 'fivemAddon' $false)
            })
    }
    return $out.ToArray()
}

# The preset key a goal stands for ('' when the goal is unknown). -Fivem adds the FiveM module where the goal allows it.
function Get-VxSetupGoalPresetKey([string]$GoalId, [bool]$Fivem = $false) {
    foreach ($g in @(Get-VxSetupGoals)) {
        if ([string]$g.id -ne $GoalId) { continue }
        $key = [string]$g.preset
        if ($Fivem -and [bool]$g.fivemAddon) { $key = $key + '+fivem' }
        $k = ConvertTo-VxPresetKey $key
        if ($null -ne $k) { return [string]$k.key }
        return ''
    }
    return ''
}

function Invoke-VxSetupApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/setup/info') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 ([ordered]@{ goals = @(Get-VxSetupGoals); setup = (Get-VxSetupDto $global:VxCtx.Settings) })
        return $true
    }
    return $false
}
