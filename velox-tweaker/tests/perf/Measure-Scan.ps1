<#
.SYNOPSIS
  VELOX scan timing harness (simulate mode). Reproducible numbers for core load, context/catalog load
  and the scan job (cold + repeat), optionally with a "Windows latency model" (see -Latency).

.DESCRIPTION
  Everything runs in-process against the real data/ catalog in simulate mode - nothing on the machine
  is changed. Each phase is timed with a Stopwatch; the scan is run -Runs times (first = cold, rest =
  repeat). Results are printed and, with -Out, written as JSON.

  The harness never needs the new code: it only calls Invoke-VxJobBody 'scan' and reads whatever
  result.perf the scan reports, so the same file produced the "before" numbers (tests/perf/baseline-before.json).

.PARAMETER Runs      How many scans (default 3: 1 cold + 2 repeat).
.PARAMETER Out       Write the numbers as JSON to this file.
.PARAMETER Latency   Path of a latency model JSON (tests/fixtures/perf/latency-windows-typical.json) or 'typical'.
                     Injects Start-Sleep into the simulated probes so a real Windows PC's CIM/process cost is
                     MODELLED (not measured). Scaled by -LatencyScale.
.PARAMETER LatencyScale  Multiplier for the model's milliseconds (default 1.0).
.PARAMETER Sequential    Force the sequential scan path (legacy behaviour: one probe after the other, no cache).
.PARAMETER Label     Free text stored in the JSON.
#>
param(
    [int]$Runs = 3,
    [string]$Out = '',
    [string]$Latency = '',
    [double]$LatencyScale = 1.0,
    [switch]$Sequential,
    [string]$Label = ''
)

$PerfRoot = $PSScriptRoot
$AppRoot = Split-Path -Parent (Split-Path -Parent $PerfRoot)
$sw = [Diagnostics.Stopwatch]::StartNew()
# the core files in the order the app loads them (core/Jobs.ps1 Get-VxCoreNames), Server last
. ([scriptblock]::Create([IO.File]::ReadAllText([IO.Path]::Combine($AppRoot, 'core', 'Common.ps1'), [Text.Encoding]::UTF8)))
. ([scriptblock]::Create([IO.File]::ReadAllText([IO.Path]::Combine($AppRoot, 'core', 'Jobs.ps1'), [Text.Encoding]::UTF8)))
foreach ($n in @(@(Get-VxCoreNames) + @('Server'))) {
    if ($n -eq 'Common' -or $n -eq 'Jobs') { continue }
    . ([scriptblock]::Create([IO.File]::ReadAllText([IO.Path]::Combine($AppRoot, 'core', $n + '.ps1'), [Text.Encoding]::UTF8)))
}
Initialize-VxRuntime
$coreLoadMs = [int]$sw.ElapsedMilliseconds

$sw.Restart()
$root = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'velox-perf-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
[void][IO.Directory]::CreateDirectory($root)
$ctx = New-VxContext -AppRoot $AppRoot -DataRoot $root -Simulate $true -SimProfile 'desktop' -DataDir ([IO.Path]::Combine($AppRoot, 'data'))
$ctx.Windows = $false
$ctx.Simulate = $true
Initialize-VxOsInfo
$null = Import-VxSettings
$null = Import-VxState
$null = Import-VxCatalog
foreach ($k in @('reg', 'svc', 'task', 'bcd', 'power', 'pws', 'feature', 'appx', 'ps')) { $ctx.Sim[$k] = @{} }
$ctx.Sim.seeded = $true
Initialize-VxSimSeed
$contextMs = [int]$sw.ElapsedMilliseconds

if ($Latency) {
    $lf = $Latency
    if ($Latency -eq 'typical') { $lf = [IO.Path]::Combine($AppRoot, 'tests', 'fixtures', 'perf', 'latency-windows-typical.json') }
    if (-not [IO.File]::Exists($lf)) { throw "Latenzmodell nicht gefunden: $lf" }
    if (Get-Command -Name 'Set-VxSimLatency' -ErrorAction SilentlyContinue) { Set-VxSimLatency $lf $LatencyScale }
    else { Write-Host 'NOTE  dieser Stand kennt kein Latenzmodell - es wird ignoriert.' -ForegroundColor Yellow }
}

$scanRuns = New-Object System.Collections.ArrayList
for ($i = 0; $i -lt $Runs; $i++) {
    $job = [hashtable]::Synchronized(@{
            id = (New-VxRandomHex 8); type = 'scan'; status = 'running'; progress = 0.0; step = ''
            log = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList)); nextIndex = 0
            result = $null; error = $null; cancel = $false; lockObj = (New-Object object)
            params = $(if ($Sequential) { [pscustomobject]@{ mode = 'sequential' } } else { [pscustomobject]@{} })
            skippable = $false; skip = $false; durationMs = $null; startTicks = [DateTime]::UtcNow.Ticks
        })
    $global:VxJob = $job
    $wall = [Diagnostics.Stopwatch]::StartNew()
    try { Invoke-VxJobBody } finally { $global:VxJob = $null }
    $ms = [int]$wall.ElapsedMilliseconds
    $perf = $null
    if ($job.status -eq 'done' -and $null -ne $job.result -and $job.result.Contains('perf')) { $perf = $job.result['perf'] }
    $o = [ordered]@{ run = ($i + 1); kind = $(if ($i -eq 0) { 'cold' } else { 'repeat' }); status = [string]$job.status; wallMs = $ms; perf = $perf }
    [void]$scanRuns.Add($o)
    Write-Host ('scan #{0} ({1}): {2} ms  status={3}' -f ($i + 1), $o.kind, $ms, $job.status)
    if ($job.status -ne 'done') { Write-Host ('  Fehler: ' + $job.error) -ForegroundColor Red }
}

$res = [ordered]@{
    label = $Label
    when = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
    host = [ordered]@{ ps = $PSVersionTable.PSVersion.ToString(); cores = [Environment]::ProcessorCount; os = [string][Environment]::OSVersion.Platform }
    catalogTweaks = @($ctx.Catalog.tweaks).Count
    sequential = [bool]$Sequential
    latencyModel = $(if ($Latency) { $Latency } else { $null })
    latencyScale = $LatencyScale
    coreLoadMs = $coreLoadMs
    contextMs = $contextMs
    runs = $scanRuns.ToArray()
}
Write-Host ('core laden: {0} ms, Kontext+Katalog: {1} ms' -f $coreLoadMs, $contextMs)
if ($Out) { [IO.File]::WriteAllText($Out, (ConvertTo-Json -InputObject $res -Depth 12), (New-Object Text.UTF8Encoding($false))); Write-Host "geschrieben: $Out" }
try { [IO.Directory]::Delete($root, $true) } catch { $null = $_ }
