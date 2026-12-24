# Probe auf echtem Windows: kuenstliches Spiel packen, Setup bauen, still installieren, aktualisieren, reparieren, entfernen,
# danach die Oberflaeche wirklich durchklicken und jeden Schritt fotografieren. Laeuft im Testmodus (/test), beruehrt also keine echte Installation.
# Aufruf aus dem Ordner zweitakt:  pwsh installer/test/windows.ps1 [-Ergebnis test-ergebnis]
param([string]$Ergebnis = 'test-ergebnis')
$ErrorActionPreference = 'Stop'; Set-Location (Join-Path $PSScriptRoot '..\..'); $env:PYTHON = 'python'
$Ergebnis = [IO.Path]::GetFullPath((Join-Path (Get-Location) $Ergebnis)); $W = Join-Path $Ergebnis 'arbeit'; New-Item -ItemType Directory -Force $W | Out-Null
$bash = @("$env:ProgramFiles\Git\bin\bash.exe", 'bash') | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
$fehler = [System.Collections.Generic.List[string]]::new()
function Pruefe([string]$was, [bool]$gut) { if ($gut) { Write-Host "  gut     $was" } else { Write-Host "  FEHLER  $was" -ForegroundColor Red; $fehler.Add($was) } }
function Ruf([string]$datei, [string[]]$werte) { & $datei @werte | Out-Host; if ($LASTEXITCODE) { throw "$datei endete mit $LASTEXITCODE" } }

Write-Host '== Kuenstliches Spiel und beide Setups'
Set-Content "$W\spiel.cs" 'using System;using System.IO;using System.Threading;class P{static void Main(string[] a){File.WriteAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"gestartet.txt"),"ja");if(a.Length>0)Thread.Sleep(1000*int.Parse(a[0]));}}'
Ruf "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" @('/nologo', '/target:winexe', "/out:$W\spiel.exe", "$W\spiel.cs")
foreach ($v in @(@('1', '1.0.0'), @('2', '1.1.0'))) {
    Ruf 'python' @('installer/werkzeug/testspiel.py', "$W\spiel$($v[0])", "$W\spiel.exe", '60', $v[0])
    Ruf $bash @('tools/make_paket.sh', "$W\spiel$($v[0])".Replace('\', '/'), "--aus=$W\paket$($v[0])".Replace('\', '/'), "--version=$($v[1])", '--teil-mb=25')
    Ruf $bash @('tools/make_installer.sh', "$W\paket$($v[0])\manifest.json".Replace('\', '/'), "--aus=$W\paket$($v[0])\ZWEITAKT-Heimsheim-Setup.exe".Replace('\', '/'))
}
$S1 = "$W\paket1\ZWEITAKT-Heimsheim-Setup.exe"; $S2 = "$W\paket2\ZWEITAKT-Heimsheim-Setup.exe"
$Ziel = "$env:SystemDrive\Spiele Übung\Mein Zweitakt"; $Stand = "$env:APPDATA\Godot\app_userdata\ZWEITAKT- HEIMSHEIM"; New-Item -ItemType Directory -Force $Stand | Out-Null; Set-Content "$Stand\spielstand.json" 'geld'
$Eintrag = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim-Test'; $Desktop = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZWEITAKT HEIMSHEIM (Test).lnk'; $Start = Join-Path ([Environment]::GetFolderPath('Programs')) 'ZWEITAKT HEIMSHEIM (Test).lnk'
function Setup([string]$exe, [string]$werte) { $p = Start-Process $exe "$werte `"/protokoll=$Ergebnis\protokoll.txt`"" -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(180000)) { $p.Kill(); return 999 }; return $p.ExitCode }
function Gleich([string]$n) { ($alle = Get-ChildItem "$W\spiel$n" -Recurse -File) | ForEach-Object { $b = Join-Path $Ziel $_.FullName.Substring("$W\spiel$n".Length + 1); if (-not (Test-Path -LiteralPath $b) -or (Get-FileHash -LiteralPath $b).Hash -ne (Get-FileHash -LiteralPath $_.FullName).Hash) { return $false } }; return $true }

Write-Host '== Still: neu, laeuft gerade, Update, Reparatur, Entfernen'
Pruefe 'neu installiert (Code 0)' ((Setup $S1 "/still /test `"/ordner=$Ziel`"") -eq 0); Pruefe 'alle Dateien gleich' (@(Gleich '1') -notcontains $false)
Pruefe 'Eintrag in Windows 1.0.0' ((Get-ItemProperty $Eintrag -ErrorAction SilentlyContinue).DisplayVersion -eq '1.0.0'); Pruefe 'Symbole auf Desktop und im Startmenue' ((Test-Path $Desktop) -and (Test-Path $Start))
Set-Content "$Ziel\meine Notiz.txt" 'bleibt'
$spiel = Start-Process "$Ziel\ZweitaktHeimsheim.exe" '60' -PassThru; Start-Sleep 1; Pruefe 'laufendes Spiel wird erkannt (Code 3)' ((Setup $S2 "/still /test `"/ordner=$Ziel`"") -eq 3); $spiel.Kill(); $spiel.WaitForExit()
Pruefe 'aktualisiert (Code 0)' ((Setup $S2 "/still /test `"/ordner=$Ziel`"") -eq 0); Pruefe 'alle Dateien neu' (@(Gleich '2') -notcontains $false); Pruefe 'eigene Datei noch da' (Test-Path "$Ziel\meine Notiz.txt"); Pruefe 'Spielstand noch da' (Test-Path "$Stand\spielstand.json"); Pruefe 'Eintrag in Windows 1.1.0' ((Get-ItemProperty $Eintrag -ErrorAction SilentlyContinue).DisplayVersion -eq '1.1.0')
$f = [IO.File]::OpenWrite("$Ziel\ZweitaktHeimsheim.pck"); $f.Position = 40000000; $f.WriteByte(7); $f.WriteByte(9); $f.Close(); Pruefe 'Datei ist beschaedigt' (@(Gleich '2') -contains $false)
Pruefe 'repariert (Code 0)' ((Setup $S2 "/still /test /reparieren `"/ordner=$Ziel`"") -eq 0); Pruefe 'alle Dateien wieder heil' (@(Gleich '2') -notcontains $false)
Remove-Item "$Ziel\meine Notiz.txt", "$Ziel\gestartet.txt" -ErrorAction SilentlyContinue   # gestartet.txt schreibt das Testspiel; fremde Dateien laesst das Setup liegen
Pruefe 'entfernen startet aus dem Spielordner' ((Setup "$Ziel\ZWEITAKT-Setup.exe" '/uninstall /still /test') -eq 0)
for ($i = 0; $i -lt 60 -and (Test-Path $Ziel); $i++) { Start-Sleep -Milliseconds 500 }
Pruefe 'Ordner ist weg' (-not (Test-Path $Ziel)); Pruefe 'Eintrag und Symbole sind weg' (-not (Test-Path $Eintrag) -and -not (Test-Path $Desktop) -and -not (Test-Path $Start)); Pruefe 'Spielstand bleibt' (Test-Path "$Stand\spielstand.json")
Pruefe 'ohne Installation: Code 1' ((Setup $S2 "/uninstall /still /test `"/ordner=$Ziel`"") -eq 1)

Write-Host '== Alle Seiten als Bild'
Pruefe 'Bildprobe (Code 0)' ((Setup $S1 "/test `"/bilder=$Ergebnis\seiten`"") -eq 0); Pruefe 'mindestens 17 Bilder' ((Get-ChildItem "$Ergebnis\seiten" -Filter *.png -ErrorAction SilentlyContinue).Count -ge 17)

Write-Host '== Oberflaeche von Hand: klicken wie ein Mensch, laden von einem langsamen Server mit einem Abriss'
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force -ErrorAction Stop | Out-Null } catch { Write-Host '  (Aufloesung bleibt)' }
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
$A = [System.Windows.Automation.AutomationElement]; $T = [System.Windows.Automation.TreeScope]; New-Item -ItemType Directory -Force "$Ergebnis\bildschirm" | Out-Null
function Foto([string]$name) { try { $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = [System.Drawing.Bitmap]::new($b.Width, $b.Height); $g = [System.Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size); $i.Save("$Ergebnis\bildschirm\$name.png"); $g.Dispose(); $i.Dispose() } catch { Write-Host "  (kein Bildschirmfoto: $_)" } }
function Knopf([int]$id, [string]$name, [int]$sekunden) {
    $c = [System.Windows.Automation.AndCondition]::new([System.Windows.Automation.PropertyCondition]::new($A::ProcessIdProperty, $id), [System.Windows.Automation.PropertyCondition]::new($A::NameProperty, $name), [System.Windows.Automation.PropertyCondition]::new($A::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button))
    $letzter = ''   # die Uhr darf nicht $t heissen: PowerShell unterscheidet $t und $T nicht
    for ($uhr = [Diagnostics.Stopwatch]::StartNew(); $uhr.Elapsed.TotalSeconds -lt $sekunden; Start-Sleep -Milliseconds 150) { try { $k = $A::RootElement.FindFirst($T::Descendants, $c); if ($k -and $k.Current.IsEnabled) { return $k } } catch { $letzter = " ($_)" } }; throw "Knopf '$name' kam nicht$letzter"
}
function Klick($k) { $k.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
$server = Start-Process python @('installer/werkzeug/testserver.py', "`"$W\paket1`"", '8765', '9', '14') -PassThru -RedirectStandardOutput "$Ergebnis\server.txt" -WindowStyle Hidden; $allein = "$W\allein"; New-Item -ItemType Directory -Force $allein | Out-Null; Copy-Item $S1 $allein
$p = Start-Process "$allein\ZWEITAKT-Heimsheim-Setup.exe" "/test /ohnedesktop /quelle=http://127.0.0.1:8765 `"/ordner=$Ziel`" `"/protokoll=$Ergebnis\protokoll_fenster.txt`"" -PassThru
try {
    Start-Sleep -Milliseconds 900; Foto '1_auftakt'; $k = Knopf $p.Id "Los geht's" 40; Start-Sleep 1; Foto '2_willkommen'; Klick $k; $k = Knopf $p.Id 'Installieren' 10; Start-Sleep 1; Foto '3_ort'; Klick $k
    foreach ($i in 1..3) { Start-Sleep -Milliseconds 1700; Foto "4_laden_$i" }; $k = Knopf $p.Id 'Spiel starten' 90; Start-Sleep 2; Foto '5_fertig'; Pruefe 'mit Fenster installiert' (@(Gleich '1') -notcontains $false); Pruefe 'kein Desktop-Symbol, wie gewuenscht' (-not (Test-Path $Desktop)); Klick $k
    Pruefe 'Setup schliesst sich' ($p.WaitForExit(15000)); Start-Sleep 1; Pruefe 'Spiel wurde gestartet' (Test-Path "$Ziel\gestartet.txt"); Remove-Item "$Ziel\gestartet.txt" -ErrorAction SilentlyContinue
    $p = Start-Process "$allein\ZWEITAKT-Heimsheim-Setup.exe" "/test /uninstall `"/ordner=$Ziel`"" -PassThru; $k = Knopf $p.Id 'Entfernen' 30; Start-Sleep 1; Foto '6_entfernen'; Klick $k; Start-Sleep 3; Foto '7_entfernt'; Pruefe 'mit Fenster entfernt' (-not (Test-Path $Ziel))
} catch { Foto '9_abbruch'; Pruefe "Oberflaeche: $_" $false } finally { foreach ($x in $p, $server) { if ($x -and -not $x.HasExited) { $x.Kill() } } }

Copy-Item $S1 "$Ergebnis\ZWEITAKT-Heimsheim-Setup_TESTPAKET.exe"; Remove-Item -Recurse -Force $W -ErrorAction SilentlyContinue; Remove-Item -Recurse -Force "$env:SystemDrive\Spiele Übung" -ErrorAction SilentlyContinue
if ($fehler.Count) { Write-Host "`n$($fehler.Count) Fehler:`n - $($fehler -join "`n - ")" -ForegroundColor Red; exit 1 }; Write-Host "`nAlles gut."
