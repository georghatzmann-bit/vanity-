# Fake PresentMon for tests/Lab.Tests.ps1: writes the fixture CSV to --output_file after a short wait.
$out = $null; $timed = 1; $pn = 'GTA5.exe'
for ($i = 0; $i -lt $args.Count; $i++) {
    switch ([string]$args[$i]) {
        '--output_file' { $out = [string]$args[$i + 1] }
        '--timed' { $timed = [int]$args[$i + 1] }
        '--process_name' { $pn = [string]$args[$i + 1] }
    }
}
if (-not $out) { [Console]::Error.WriteLine('missing --output_file'); exit 2 }
if ($env:VELOX_FAKE_PM_FAIL -eq 'denied') { [Console]::Error.WriteLine('error: failed to start trace session (access denied)'); exit 5 }
Start-Sleep -Milliseconds ([math]::Min(1500, 200 * $timed))
$src = Join-Path $PSScriptRoot 'presentmon-2.6.1-gta5.csv'
[IO.File]::WriteAllText($out, [IO.File]::ReadAllText($src).Replace('GTA5.exe', $pn))
Write-Output 'Capture complete.'
exit 0
