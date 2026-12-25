# Probe auf echtem Windows: kuenstliches Spiel ablegen, Launcher bauen, still installieren, aktualisieren, reparieren, umziehen, entfernen,
# danach die Oberflaeche wirklich durchklicken und jeden Schritt fotografieren. Laeuft im Testmodus (/test), beruehrt also keine echte Installation.
# Aufruf aus dem Ordner zweitakt:  pwsh installer/test/windows.ps1 [-Ergebnis test-ergebnis]
param([string]$Ergebnis = 'test-ergebnis')
$ErrorActionPreference = 'Stop'; Set-Location (Join-Path $PSScriptRoot '..\..'); $env:PYTHON = 'python'
$Ergebnis = [IO.Path]::GetFullPath((Join-Path (Get-Location) $Ergebnis)); $W = Join-Path $Ergebnis 'arbeit'; New-Item -ItemType Directory -Force $W | Out-Null
$bash = @("$env:ProgramFiles\Git\bin\bash.exe", 'bash') | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
$fehler = [System.Collections.Generic.List[string]]::new()
function Pruefe([string]$was, [bool]$gut) { if ($gut) { Write-Host "  gut     $was" } else { Write-Host "  FEHLER  $was" -ForegroundColor Red; $fehler.Add($was) } }
function Ruf([string]$datei, [string[]]$werte) { & $datei @werte | Out-Host; if ($LASTEXITCODE) { throw "$datei endete mit $LASTEXITCODE" } }

Write-Host '== Kuenstliches Spiel, Launcher, zwei Ablagen'
Set-Content "$W\spiel.cs" 'using System;using System.IO;using System.Threading;class P{static int Main(string[] a){var o=AppDomain.CurrentDomain.BaseDirectory;File.WriteAllText(Path.Combine(o,"gestartet.txt"),"ja");if(File.Exists(Path.Combine(o,"kaputt.txt")))return 5;Thread.Sleep(a.Length>0?1000*int.Parse(a[0]):8000);return 0;}}'
Ruf "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" @('/nologo', '/target:winexe', "/out:$W\spiel.exe", "$W\spiel.cs"); Ruf 'python' @('-m', 'pip', 'install', '-q', 'numpy')
foreach ($v in @(@('1', '9.9.1', '2.0.0'), @('2', '9.9.2', '2.0.1'))) {
    Ruf 'python' @('installer/werkzeug/testspiel.py', "$W\spiel$($v[0])", "$W\spiel.exe", '60', '1')
    if ($v[0] -eq '2') { $f = [IO.File]::OpenWrite("$W\spiel2\ZweitaktHeimsheim.pck"); $f.Position = 20000000; $z = [byte[]]::new(3000000); [Random]::new(5).NextBytes($z); $f.Write($z, 0, $z.Length); $f.Close() }      # wie ein echtes Update: in der Mitte anders
    Set-Content "$W\neu$($v[0]).txt" "$($v[1])`nNeu in $($v[1]):`n- Das hier ist eine Probe mit einem kleinen Testspiel.`n- Es zeigt, wie Neuigkeiten aussehen." -Encoding utf8
    Ruf $bash @('tools/make_installer.sh', "--aus=$W\launcher$($v[0])\ZWEITAKT-Launcher.exe".Replace('\', '/'), "--version=$($v[2])")
    Ruf 'python' @('tools/ablage.py', "$W\spiel$($v[0])", "--version=$($v[1])", "--launcher=$W\launcher$($v[0])\ZWEITAKT-Launcher.exe", "--neues=$W\neu$($v[0]).txt", "--aus=$W\ablage$($v[0])", '--schnell')
}
$L1 = "$W\launcher1\ZWEITAKT-Launcher.exe"; $L2 = "$W\launcher2\ZWEITAKT-Launcher.exe"; Pruefe ('Launcher ist klein ({0:N0} KB)' -f ((Get-Item $L1).Length / 1000)) ((Get-Item $L1).Length -le 2500000)
$Ziel = "$env:SystemDrive\Spiele Übung\Mein Zweitakt"; $Neben = "$env:SystemDrive\Spiele Übung\Woanders"; $Stand = "$env:APPDATA\Godot\app_userdata\ZWEITAKT- HEIMSHEIM"; New-Item -ItemType Directory -Force $Stand | Out-Null; Set-Content "$Stand\spielstand.json" 'geld'
$Eintrag = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim-Test'; $Desktop = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZWEITAKT HEIMSHEIM (Test).lnk'; $Start = Join-Path ([Environment]::GetFolderPath('Programs')) 'ZWEITAKT HEIMSHEIM (Test).lnk'
function Launcher([string]$exe, [string]$werte) { $p = Start-Process $exe "$werte `"/protokoll=$Ergebnis\protokoll.txt`"" -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(180000)) { $p.Kill(); return 999 }; return $p.ExitCode }
function Gleich([string]$n, [string]$ort = $Ziel) { ($alle = Get-ChildItem "$W\spiel$n" -Recurse -File) | ForEach-Object { $b = Join-Path "$ort\spiel" $_.FullName.Substring("$W\spiel$n".Length + 1); if (-not (Test-Path -LiteralPath $b) -or (Get-FileHash -LiteralPath $b).Hash -ne (Get-FileHash -LiteralPath $_.FullName).Hash) { return $false } }; return $true }
function Version { (Get-ItemProperty $Eintrag -ErrorAction SilentlyContinue).DisplayVersion }

Write-Host '== Still: neu, laeuft gerade, Update, Reparatur, Umzug, Entfernen'
Pruefe 'neu installiert (Code 0)' ((Launcher $L1 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage1`"") -eq 0); Pruefe 'alle Dateien gleich' (@(Gleich '1') -notcontains $false)
Pruefe 'Eintrag in Windows 9.9.1' ((Version) -eq '9.9.1'); Pruefe 'Symbole auf Desktop und im Startmenue' ((Test-Path $Desktop) -and (Test-Path $Start))
Pruefe 'Symbol oeffnet den Launcher' ((New-Object -ComObject WScript.Shell).CreateShortcut($Desktop).TargetPath -eq "$Ziel\ZWEITAKT-Launcher.exe")
Set-Content "$Ziel\spiel\meine Notiz.txt" 'bleibt'
$spiel = Start-Process "$Ziel\spiel\ZweitaktHeimsheim.exe" '60' -PassThru; Start-Sleep 1; Pruefe 'laufendes Spiel wird erkannt (Code 3)' ((Launcher $L2 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage2`"") -eq 3); $spiel.Kill(); $spiel.WaitForExit()
Pruefe 'aktualisiert (Code 0)' ((Launcher $L2 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage2`"") -eq 0); Pruefe 'alle Dateien neu' (@(Gleich '2') -notcontains $false); Pruefe 'eigene Datei noch da' (Test-Path "$Ziel\spiel\meine Notiz.txt"); Pruefe 'Spielstand noch da' (Test-Path "$Stand\spielstand.json"); Pruefe 'Eintrag in Windows 9.9.2' ((Version) -eq '9.9.2')
$m = [regex]::Matches((Get-Content "$Ergebnis\protokoll.txt" -Raw), 'Vom alten Spiel .*bernommen: (\d+) von (\d+)') | Select-Object -Last 1; Pruefe "das meiste kam vom alten Spiel ($(if ($m) { $m.Groups[1].Value + ' von ' + $m.Groups[2].Value } else { 'keine Angabe' }))" ($m -and [int]$m.Groups[1].Value -ge 0.8 * [int]$m.Groups[2].Value); Pruefe 'neuer Launcher liegt im Ordner' ((Get-Item "$Ziel\ZWEITAKT-Launcher.exe").VersionInfo.FileVersion -like '2.0.1*')
$f = [IO.File]::OpenWrite("$Ziel\spiel\ZweitaktHeimsheim.pck"); $f.Position = 40000000; $f.WriteByte(7); $f.WriteByte(9); $f.Close(); Pruefe 'Datei ist beschaedigt' (@(Gleich '2') -contains $false)
Pruefe 'repariert (Code 0)' ((Launcher "$Ziel\ZWEITAKT-Launcher.exe" "/still /test /reparieren `"/quelle=$W\ablage2`"") -eq 0); Pruefe 'alle Dateien wieder heil' (@(Gleich '2') -notcontains $false)
New-Item -ItemType Directory -Force $Neben | Out-Null; Set-Content "$Neben\fremd.txt" 'x'; Remove-Item "$Ziel\spiel\meine Notiz.txt", "$Ziel\spiel\gestartet.txt" -ErrorAction SilentlyContinue   # fremde Dateien laesst der Launcher liegen
Pruefe 'umgezogen (Code 0)' ((Launcher "$Ziel\ZWEITAKT-Launcher.exe" "/still /test `"/umziehen=$Neben`"") -eq 0); Pruefe 'Spiel heil am neuen Ort, alter Ordner weg' ((@(Gleich '2' "$Neben\ZweitaktHeimsheim") -notcontains $false) -and -not (Test-Path $Ziel))
Pruefe 'entfernen startet aus dem Spielordner' ((Launcher "$Neben\ZweitaktHeimsheim\ZWEITAKT-Launcher.exe" '/uninstall /still /test') -eq 0)
for ($i = 0; $i -lt 60 -and (Test-Path "$Neben\ZweitaktHeimsheim"); $i++) { Start-Sleep -Milliseconds 500 }
Pruefe 'Ordner ist weg, fremde Datei bleibt' (-not (Test-Path "$Neben\ZweitaktHeimsheim") -and (Test-Path "$Neben\fremd.txt")); Pruefe 'Eintrag und Symbole sind weg' (-not (Test-Path $Eintrag) -and -not (Test-Path $Desktop) -and -not (Test-Path $Start)); Pruefe 'Spielstand bleibt' (Test-Path "$Stand\spielstand.json")
Pruefe 'ohne Installation: Code 1' ((Launcher $L2 "/uninstall /still /test `"/ordner=$Ziel`"") -eq 1)

Write-Host '== Alle Seiten als Bild'
Pruefe 'Bildprobe (Code 0)' ((Launcher $L1 "/test `"/bilder=$Ergebnis\seiten`"") -eq 0); Pruefe 'mindestens 22 Bilder' ((Get-ChildItem "$Ergebnis\seiten" -Filter *.png -ErrorAction SilentlyContinue).Count -ge 22)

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
function Server([string]$ablage, [string[]]$mehr) { Start-Process python (@('installer/werkzeug/testserver.py', "`"$ablage`"", '8765') + $mehr) -PassThru -RedirectStandardOutput "$Ergebnis\server_$(Split-Path $ablage -Leaf).txt" -WindowStyle Hidden }
function Fenster([string]$exe, [string]$werte) { Start-Process $exe "/test /quelle=http://127.0.0.1:8765 $werte `"/protokoll=$Ergebnis\protokoll_fenster.txt`"" -PassThru }
# Wie viele Downloads laufen zugleich? Der Testserver zaehlt mit. Eigener Lauf ohne Abriss und ohne Pause, denn danach zaehlt er alte Leitungen kurz mit
$server = Server "$W\ablage1" @('--mbs=20'); for ($i = 0; $i -lt 50; $i++) { try { [System.Net.Sockets.TcpClient]::new('127.0.0.1', 8765).Dispose(); break } catch { Start-Sleep -Milliseconds 200 } }
$code = Launcher $L1 "/still /test `"/ordner=$Ziel`" /quelle=http://127.0.0.1:8765"; $server.Kill(); $server.WaitForExit()
$zugleich = [int]((Select-String -LiteralPath "$Ergebnis\server_ablage1.txt" -Pattern '^--- gleichzeitig: (\d+)$' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Measure-Object -Maximum).Maximum)
Pruefe 'still vom Server installiert (Code 0)' ($code -eq 0); Pruefe "laedt mit mehreren Leitungen, hoechstens 6 ($zugleich gezaehlt)" ($zugleich -ge 3 -and $zugleich -le 6); Pruefe 'wieder entfernt' ((Launcher $L1 "/uninstall /still /test `"/ordner=$Ziel`"") -eq 0)
$server = Server "$W\ablage1" @('--mbs=6', '--abriss=14'); $p = Fenster $L1 "/ohnedesktop `"/ordner=$Ziel`""
try {
    Start-Sleep -Milliseconds 900; Foto '1_auftakt'; $k = Knopf $p.Id 'Installieren' 40; Start-Sleep 2; Foto '2_installieren'; Klick $k
    $k = Knopf $p.Id 'Pause' 20; Start-Sleep 2; Foto '3_laden'; Klick $k; $k = Knopf $p.Id 'Weiter' 10; Start-Sleep 1; Foto '4_pause'; Klick $k; Start-Sleep 2; Foto '5_laden'
    $k = Knopf $p.Id 'Spielen' 120; Start-Sleep 2; Foto '6_fertig'; Pruefe 'mit Fenster installiert' (@(Gleich '1') -notcontains $false); Pruefe 'kein Desktop-Symbol, wie gewuenscht' (-not (Test-Path $Desktop)); Klick (Knopf $p.Id 'Einstellungen' 10); Start-Sleep 2; Foto '7_einstellungen'; Klick (Knopf $p.Id 'Mehr' 10); Start-Sleep 2; Foto '8_mehr'; Klick (Knopf $p.Id "Zurück" 10); Klick (Knopf $p.Id 'Fertig' 10); $k = Knopf $p.Id 'Spielen' 10; Start-Sleep 1; Foto '9_uebersicht'; Klick $k
    Pruefe 'Launcher schliesst sich' ($p.WaitForExit(30000)); Pruefe 'Spiel wurde gestartet' (Test-Path "$Ziel\spiel\gestartet.txt"); Remove-Item "$Ziel\spiel\gestartet.txt" -ErrorAction SilentlyContinue
    if ((Get-Content "$Ergebnis\protokoll_fenster.txt" -Raw) -match 'Fenster da nach (\d+) ms') { Pruefe "Fenster war nach $($Matches[1]) ms da" ([int]$Matches[1] -lt 4000) }      # auf dem Baurechner, ohne Grafikkarte und beim allerersten Start
    $server.Kill(); $server = Server "$W\ablage2" @(); $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; $k = Knopf $p.Id 'Aktualisieren' 40; Start-Sleep 2; Foto '10_aktualisieren'; Klick $k; $k = Knopf $p.Id 'Spielen' 60; Start-Sleep 1; Pruefe 'mit Fenster aktualisiert' (@(Gleich '2') -notcontains $false); Pruefe 'Launcher hat sich selbst erneuert' ((Get-Item "$Ziel\ZWEITAKT-Launcher.exe").VersionInfo.FileVersion -like '2.0.1*')
    Set-Content "$Ziel\spiel\kaputt.txt" 'x'; Klick $k; $null = Knopf $p.Id 'Zurücksetzen und starten' 30; Start-Sleep 1; Foto '11_startproblem'; Pruefe 'Hilfe, wenn das Spiel gleich ausgeht' $true; $p.Kill(); $p.WaitForExit(); Remove-Item "$Ziel\spiel\kaputt.txt", "$Ziel\spiel\gestartet.txt" -ErrorAction SilentlyContinue
    $server.Kill(); $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; $k = Knopf $p.Id 'Spielen' 40; Start-Sleep 6; Foto '12_ohne_internet'; Pruefe 'ohne Server geht Spielen trotzdem' (Knopf $p.Id 'Spielen' 5).Current.IsEnabled; $p.Kill(); $p.WaitForExit()
    $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" '/uninstall'; Start-Sleep 2; $p = Get-Process ZWEITAKT-Launcher | Select-Object -First 1; $k = Knopf $p.Id 'Entfernen' 30; Start-Sleep 1; Foto '13_entfernen'; Klick $k; Start-Sleep 4; Foto '14_entfernt'; Pruefe 'mit Fenster entfernt' (-not (Test-Path $Ziel)); Klick (Knopf $p.Id 'Schließen' 10)
} catch { Foto '99_abbruch'; Pruefe "Oberflaeche: $_" $false } finally { foreach ($x in $p, $server) { if ($x -and -not $x.HasExited) { $x.Kill() } } }

Copy-Item $L1 "$Ergebnis\ZWEITAKT-Launcher.exe"; Remove-Item -Recurse -Force $W -ErrorAction SilentlyContinue; Remove-Item -Recurse -Force "$env:SystemDrive\Spiele Übung" -ErrorAction SilentlyContinue
if ($fehler.Count) { Write-Host "`n$($fehler.Count) Fehler:`n - $($fehler -join "`n - ")" -ForegroundColor Red; exit 1 }; Write-Host "`nAlles gut."
