# Probe der Testversion auf echtem Windows: genau die Dateien, die spaeter im Download liegen, installieren, spielen lassen, entfernen.
# Aufruf aus dem Ordner zweitakt:  pwsh tools/ci_windows.ps1 -Paket <ordner mit Setup und Teilen> [-Ergebnis test-ergebnis] [-Fahrt 40]
# Der Rechner bei GitHub hat keine Grafikkarte. Das Bild rechnet dort der Prozessor (Mesa lavapipe fuer Vulkan, sonst Direct3D 12): sehr langsam, mit Vulkan aber derselbe Weg
# durch die Grafik wie beim Spieler. Was nur an der Langsamkeit liegt, ist deshalb ein Hinweis und kein Fehler.
param([Parameter(Mandatory)][string]$Paket, [string]$Ergebnis = 'test-ergebnis', [int]$Fahrt = 40)
$ErrorActionPreference = 'Stop'; Set-Location (Join-Path $PSScriptRoot '..')
$Paket = (Resolve-Path $Paket).Path; $Ergebnis = [IO.Path]::GetFullPath((Join-Path (Get-Location) $Ergebnis)); New-Item -ItemType Directory -Force $Ergebnis | Out-Null
$fehler = [System.Collections.Generic.List[string]]::new(); $hinweise = [System.Collections.Generic.List[string]]::new(); $gut = [System.Collections.Generic.List[string]]::new()
function Pruefe([string]$was, [bool]$ok) { if ($ok) { Write-Host "  gut     $was"; $gut.Add($was) } else { Write-Host "  FEHLER  $was" -ForegroundColor Red; $fehler.Add($was) } }
function Hinweis([string]$was) { Write-Host "  Hinweis $was" -ForegroundColor Yellow; $hinweise.Add($was) }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Foto([string]$name) { try { $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = [System.Drawing.Bitmap]::new($b.Width, $b.Height); $g = [System.Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size); $i.Save("$Ergebnis\bildschirm_$name.png"); $g.Dispose(); $i.Dispose() } catch { Write-Host "  (kein Bildschirmfoto: $_)" } }
# Helligkeit (0 bis 255) und Streuung eines Bildes. Gemessen: Ladebildschirm hell 26 bis 38, Hauptmenue 62, Fahrt durch den Ort 128; ein leeres Bild streut nicht
function Bildwerte([string]$datei) {
    if (-not (Test-Path $datei)) { return @{ da = $false; hell = 0; streuung = 0 } }
    $q = [System.Drawing.Image]::FromFile($datei); $k = [System.Drawing.Bitmap]::new($q, 48, 27); $q.Dispose(); $w = foreach ($y in 0..26) { foreach ($x in 0..47) { $k.GetPixel($x, $y).GetBrightness() * 255 } }; $k.Dispose()
    $m = ($w | Measure-Object -Average).Average; return @{ da = $true; hell = $m; streuung = [math]::Sqrt((($w | ForEach-Object { ($_ - $m) * ($_ - $m) }) | Measure-Object -Average).Average) }
}

$Setup = Join-Path $Paket 'ZWEITAKT-Heimsheim-Setup.exe'; $Ziel = Join-Path $env:LOCALAPPDATA 'Programs\ZweitaktHeimsheim'; $Exe = Join-Path $Ziel 'ZweitaktHeimsheim.exe'
$Eintrag = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim'; $Links = @((Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZWEITAKT HEIMSHEIM.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'ZWEITAKT HEIMSHEIM.lnk'))
function Setup([string]$datei, [string]$werte, [string]$protokoll) { $p = Start-Process $datei "$werte `"/protokoll=$protokoll`"" -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(900000)) { $p.Kill(); return 999 }; return $p.ExitCode }

Write-Host '== Paket'
Get-ChildItem $Paket | ForEach-Object { Write-Host ('  {0,14:N0}  {1}' -f $_.Length, $_.Name) }
$teile = @(Get-ChildItem $Paket -Filter 'ZWEITAKT-Heimsheim-App-*.zip'); Pruefe 'Setup, Teile und Anleitung liegen nebeneinander' ((Test-Path $Setup) -and $teile.Count -ge 1 -and (Test-Path (Join-Path $Paket 'ANLEITUNG.txt')))

Write-Host '== Installieren: still, ohne Internet, mit den Teilen neben dem Setup'
$regel = $null; try { $regel = New-NetFirewallRule -DisplayName 'ZWEITAKT Probe ohne Netz' -Direction Outbound -Program $Setup -Action Block } catch { Write-Host "  (Netz liess sich nicht sperren: $_)" }
$uhr = [Diagnostics.Stopwatch]::StartNew(); $code = Setup $Setup '/still' "$Ergebnis\setup.txt"; $dauer = [int]$uhr.Elapsed.TotalSeconds; $text = Get-Content "$Ergebnis\setup.txt" -Raw -ErrorAction SilentlyContinue
Pruefe "installiert in $dauer s (Code $code)" ($code -eq 0)
if ($regel) { Remove-NetFirewallRule -DisplayName 'ZWEITAKT Probe ohne Netz' }
foreach ($t in $teile) { Pruefe "$($t.Name) kam aus dem Ordner" ($text -match [regex]::Escape("$($t.Name): liegt bereit")) }; Pruefe 'nichts aus dem Netz geladen' ($text -notmatch ': geladen,')
Pruefe 'Spiel liegt im Ordner' ((Test-Path $Exe) -and (Test-Path (Join-Path $Ziel 'ZweitaktHeimsheim.pck'))); Pruefe 'in Windows eingetragen, Symbole auf Desktop und im Startmenue' ((Test-Path $Eintrag) -and @($Links | Where-Object { Test-Path $_ }).Count -eq 2)
if ($code -ne 0) { Write-Host $text; throw 'Ohne Installation geht es nicht weiter.' }
Write-Host ('  Version {0}, {1:N0} MB' -f (Get-ItemProperty $Eintrag).DisplayVersion, ((Get-ChildItem $Ziel -Recurse -File | Measure-Object Length -Sum).Sum / 1MB))

# Startet das installierte Spiel und wartet. Liefert Protokoll, Rueckgabewert und ob es abgebrochen werden musste
function Spiel([string]$name, [string]$schalter, [string]$eigene, [int]$sekunden, [string]$bis = '') {      # $bis: so lange warten, bis diese Zeile im Protokoll steht
    $log = "$Ergebnis\spiel_$name.txt"; $z = "$schalter --log-file `"$log`""; if ($eigene) { $z += " -- $eigene" }; $uhr = [Diagnostics.Stopwatch]::StartNew(); $p = Start-Process $Exe $z -PassThru -WorkingDirectory $Ziel; $null = $p.Handle; $spitze = 0; $foto = 0
    while (-not $p.HasExited -and $uhr.Elapsed.TotalSeconds -lt $sekunden) { Start-Sleep -Milliseconds 500; try { $p.Refresh(); $spitze = [math]::Max($spitze, $p.PeakWorkingSet64) } catch { }; if ($schalter -notmatch 'headless' -and $uhr.Elapsed.TotalSeconds -gt 45 * ($foto + 1) -and $foto -lt 4) { $foto++; Foto "${name}_$foto" }; if ($bis -and (Get-Content $log -Raw -ErrorAction SilentlyContinue) -match $bis) { Start-Sleep 5; break } }
    $abbruch = -not $p.HasExited; if ($abbruch) { if ($schalter -notmatch 'headless') { Foto "${name}_ende" }; $p.Kill() }; $p.WaitForExit(); $t = Get-Content $log -Raw -ErrorAction SilentlyContinue; if (-not $t) { $t = '' }
    Write-Host ("  {0}: {1:N0} s, Rueckgabe {2}, Speicher bis {3:N0} MB{4}" -f $name, $uhr.Elapsed.TotalSeconds, $p.ExitCode, ($spitze / 1MB), $(if ($abbruch) { ', nach Zeitgrenze beendet' })); ($t -split "`n" | Where-Object { $_ -match '^\[Selbsttest\]|^SCRIPT ERROR|^ERROR|^Grafik|^Start angehalten' } | Select-Object -First 60) | ForEach-Object { Write-Host "    $($_.TrimEnd())" }
    return @{ text = $t; code = $p.ExitCode; abbruch = $abbruch; maengel = @([regex]::Matches($t, '(?m)^\[Selbsttest\] FEHLER (.*)$') | ForEach-Object { $_.Groups[1].Value.Trim() }); fertig = $t -match '\[Selbsttest\] FERTIG'; skript = ([regex]::Matches($t, '(?m)^(SCRIPT ERROR|.*Parse Error)')).Count }
}
$egal = 'Faehrt danach weiter'          # der Autopilot bleibt manchmal an einem Zaun haengen, das ist kein Fehler im Paket

Write-Host '== Spielen ohne Bild: Menue, neues Spiel, Fahrt durch den Ort, alle Bildschirme'
$r = Spiel 'ohne_bild' '--headless' '--selbsttest=60' 600
Pruefe 'Selbsttest ohne Bild lief bis zum Ende' ($r.fertig -and -not $r.abbruch); Pruefe 'keine Skriptfehler' ($r.skript -eq 0)
foreach ($m in $r.maengel) { if ($m.StartsWith($egal)) { Hinweis "Autopilot: $m" } else { Pruefe "Selbsttest: $m" $false } }

Write-Host '== Spielen mit Fenster, Bild vom Prozessor gerechnet'
function Vulkan_bereitstellen {
    $w = Join-Path ([IO.Path]::GetTempPath()) 'zt_vulkan'; New-Item -ItemType Directory -Force $w | Out-Null
    foreach ($q in @(@('mesa.7z', 'https://github.com/pal1000/mesa-dist-win/releases/download/26.3.2/mesa3d-26.3.2-release-msvc.7z', 'C84F03AB5732298821E9D72C9D459F5301A1F1A98CE9A195F0E5FABFC8056D08'), @('loader.zip', 'https://sdk.lunarg.com/sdk/download/1.4.370.0/windows/VulkanRT-X64-1.4.370.0-Components.zip', 'C6DA9E9A9CD77302E93FA4D1C5E1BBE7587ABAD80108D5DBEBEBE0D9EE9DD82F'))) {
        Invoke-WebRequest $q[1] -OutFile "$w\$($q[0])" -MaximumRetryCount 4 -RetryIntervalSec 5; if ((Get-FileHash "$w\$($q[0])").Hash -ne $q[2]) { throw "Pruefsumme von $($q[1]) stimmt nicht" }; 7z x "$w\$($q[0])" "-o$w\$([IO.Path]::GetFileNameWithoutExtension($q[0]))" -y | Out-Null; if ($LASTEXITCODE) { throw "7z: $($q[0])" }
    }
    Copy-Item (Get-ChildItem "$w\loader" -Recurse -Filter vulkan-1.dll | Where-Object { $_.Directory.Name -eq 'x64' }).FullName "$env:WINDIR\System32\vulkan-1.dll" -Force
    # in die Registrierung statt per Umgebungsvariable: die beachtet der Vulkan-Lader bei Prozessen mit Adminrechten nicht
    $k = 'HKLM:\SOFTWARE\Khronos\Vulkan\Drivers'; New-Item $k -Force | Out-Null; New-ItemProperty $k -Name "$w\mesa\x64\lvp_icd.x86_64.json" -Value 0 -PropertyType DWord -Force | Out-Null
    # Gegenprobe, bevor das Spiel startet: meldet sich der Software-Treiber?
    $info = & (Get-ChildItem "$w\loader" -Recurse -Filter vulkaninfo.exe | Where-Object { $_.Directory.Name -eq 'x64' }).FullName --summary 2>&1 | Out-String; $info | Out-File "$Ergebnis\vulkaninfo.txt" -Encoding utf8
    if ($info -notmatch 'llvmpipe') { throw 'vulkaninfo findet den Treiber lavapipe nicht (siehe vulkaninfo.txt)' }
}
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force -ErrorAction Stop | Out-Null } catch { Write-Host '  (Aufloesung bleibt)' }
$wege = @('d3d12'); try { Vulkan_bereitstellen; $wege = @('vulkan', 'd3d12') } catch { Hinweis "Software-Vulkan liess sich nicht einrichten: $_" }
$lief = $false
foreach ($weg in $wege) {
    $bilder = "$Ergebnis\bilder_$weg"; $r = Spiel "fenster_$weg" "--rendering-driver $weg --windowed --resolution 960x540" "--selbsttest=$Fahrt --stufe=niedrig `"--bilder=$bilder`"" 1800
    if ($r.text -notmatch '(?m)^Grafikart: (\w+), forward_plus') { Hinweis "Grafik ueber $weg kam auf diesem Rechner nicht hoch (Rueckgabe $($r.code))"; continue }
    # Das Spiel weicht selbst auf Direct3D 12 aus, wenn Vulkan nicht geht. Der Lauf zaehlt dann trotzdem, nur eben fuer den anderen Weg
    $art = $Matches[1]; $lief = $true; if ($art -ne $weg) { Hinweis "Vulkan ging auf diesem Rechner nicht, das Spiel ist von selbst auf $art ausgewichen" }
    Pruefe "Fenster ($art): keine Skriptfehler" ($r.skript -eq 0); Pruefe "Fenster ($art): nicht abgestuerzt" ($r.fertig -or $r.abbruch)
    $m0 = Bildwerte "$bilder\0_menue.png"; $m4 = Bildwerte "$bilder\4_menue.png"; $menue = if ($m4.da) { $m4 } else { $m0 }
    if ($menue.da) { Pruefe ("Fenster ($art): Menue ist zu sehen (hell {0:N0}, Streuung {1:N0})" -f $menue.hell, $menue.streuung) ($menue.hell -gt 48 -and $menue.streuung -gt 20) } else { Hinweis "Fenster ($art): bis ins Menue hat die Zeit nicht gereicht" }
    $stadt = Bildwerte "$bilder\2_fahrt01.png"
    if ($stadt.da) { Pruefe ("Fenster ($art): Stadt ist zu sehen (hell {0:N0}, Streuung {1:N0})" -f $stadt.hell, $stadt.streuung) ($stadt.hell -gt 80 -and $stadt.streuung -gt 20) } else { Hinweis "Fenster ($art): bis in die Stadt hat die Zeit nicht gereicht" }
    # Zu langsam gefahren ist hier normal. Fehlermeldungen der Engine sind es nicht: sie treffen auch den Spieler
    foreach ($m in $r.maengel) { if ($m.StartsWith('Keine Fehlermeldungen')) { Pruefe "Fenster ($art), Selbsttest: $m" $false } else { Hinweis "Fenster ($art), Selbsttest: $m" } }
    break
}
if (-not $lief) { Hinweis 'Ohne Grafikkarte liess sich das Bild hier gar nicht pruefen. Das sagt nichts ueber einen PC mit Grafikkarte.' }

Write-Host '== Start wie beim Spieler, aber ohne Grafikkarte: muss verstaendlich Bescheid sagen'
$r = Spiel 'ohne_grafikkarte' '' '' 90 '(?m)^Start angehalten'
if ($r.text -match '(?m)^Start angehalten: (\w+)') { Pruefe "Spiel sagt Bescheid ($($Matches[1])), statt zu ruckeln" $true } else { Hinweis 'Die Seite "Windows benutzt deine Grafikkarte nicht" kam nicht, das Spiel hat einfach angefangen zu laden (startklar.gd, hindernis)' }

Write-Host '== Entfernen'
Pruefe 'entfernt (Code 0)' ((Setup (Join-Path $Ziel 'ZWEITAKT-Setup.exe') '/uninstall /still' "$Ergebnis\entfernen.txt") -eq 0); for ($i = 0; $i -lt 60 -and (Test-Path $Ziel); $i++) { Start-Sleep -Milliseconds 500 }
Pruefe 'Ordner, Eintrag und Symbole sind weg' (-not (Test-Path $Ziel) -and -not (Test-Path $Eintrag) -and @($Links | Where-Object { Test-Path $_ }).Count -eq 0)

if ($env:GITHUB_STEP_SUMMARY) {
    $z = @('### Probe auf Windows', '') + ($fehler | ForEach-Object { "- :x: $_" }) + ($hinweise | ForEach-Object { "- :warning: $_" }) + ($gut | ForEach-Object { "- :white_check_mark: $_" }); $z -join "`n" | Out-File $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}
if ($fehler.Count) { Write-Host "`n$($fehler.Count) Fehler:`n - $($fehler -join "`n - ")" -ForegroundColor Red; exit 1 }; Write-Host "`nAlles gut, $($hinweise.Count) Hinweise."; exit 0
