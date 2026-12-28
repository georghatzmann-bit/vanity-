# Probe auf echtem Windows: kuenstliches Spiel ablegen, Launcher bauen, still installieren, aktualisieren, reparieren, umziehen, entfernen,
# dann jeden Weg nachstellen, auf dem ein Freund kein "Aktualisieren" sieht (a alter Installer, b kopierter Ordner, c Netz, d Launcher bleibt offen, e Launcher selbst alt),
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
foreach ($v in '1', '2') { Set-Content "$W\fassung$v.cs" ('[assembly:System.Reflection.AssemblyFileVersion("9.9.' + $v + '.0")]')
    Ruf "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" @('/nologo', '/target:winexe', '/codepage:65001', "/out:$W\spiel$v.exe", "$W\fassung$v.cs", 'installer\werkzeug\testspiel.cs') }
Ruf 'python' @('-m', 'pip', 'install', '-q', 'numpy')
foreach ($v in @(@('1', '9.9.1', '3.0.0'), @('2', '9.9.2', '3.0.1'))) {
    Ruf 'python' @('installer/werkzeug/testspiel.py', "$W\spiel$($v[0])", "$W\spiel$($v[0]).exe", '60', '1')
    if ($v[0] -eq '2') { $f = [IO.File]::OpenWrite("$W\spiel2\ZweitaktHeimsheim.pck"); $f.Position = 20000000; $z = [byte[]]::new(3000000); [Random]::new(5).NextBytes($z); $f.Write($z, 0, $z.Length); $f.Close() }      # wie ein echtes Update: in der Mitte anders
    Set-Content "$W\neu$($v[0]).txt" "$($v[1])`nNeu in $($v[1]):`n- Das hier ist eine Probe mit einem kleinen Testspiel.`n- Es zeigt, wie Neuigkeiten aussehen." -Encoding utf8
    Ruf $bash @('tools/make_installer.sh', "--aus=$W\launcher$($v[0])\ZWEITAKT-Launcher.exe".Replace('\', '/'), "--version=$($v[2])")
    Ruf 'python' @('tools/ablage.py', "$W\spiel$($v[0])", "--version=$($v[1])", "--launcher=$W\launcher$($v[0])\ZWEITAKT-Launcher.exe", "--neues=$W\neu$($v[0]).txt", "--aus=$W\ablage$($v[0])", '--schnell')
}
$L1 = "$W\launcher1\ZWEITAKT-Launcher.exe"; $L2 = "$W\launcher2\ZWEITAKT-Launcher.exe"; $LAlt = "$W\launcher_alt.exe"; Copy-Item $L1 $LAlt; Pruefe ('Launcher ist klein ({0:N0} KB)' -f ((Get-Item $L1).Length / 1000)) ((Get-Item $L1).Length -le 3000000)
$Ziel = "$env:SystemDrive\Spiele Übung\Mein Zweitakt"; $Neben = "$env:SystemDrive\Spiele Übung\Woanders"; $Stand = "$env:APPDATA\Godot\app_userdata\ZWEITAKT- HEIMSHEIM"; New-Item -ItemType Directory -Force $Stand | Out-Null; Set-Content "$Stand\spielstand.json" 'geld'
$Eintrag = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim-Test'; $Desktop = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ZWEITAKT HEIMSHEIM (Test).lnk'; $Start = Join-Path ([Environment]::GetFolderPath('Programs')) 'ZWEITAKT HEIMSHEIM (Test).lnk'
function Launcher([string]$exe, [string]$werte) { $p = Start-Process $exe "$werte `"/protokoll=$Ergebnis\protokoll.txt`"" -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(180000)) { $p.Kill(); return 999 }; return $p.ExitCode }
function Gleich([string]$n, [string]$ort = $Ziel) { ($alle = Get-ChildItem "$W\spiel$n" -Recurse -File) | ForEach-Object { $b = Join-Path "$ort\spiel" $_.FullName.Substring("$W\spiel$n".Length + 1); if (-not (Test-Path -LiteralPath $b) -or (Get-FileHash -LiteralPath $b).Hash -ne (Get-FileHash -LiteralPath $_.FullName).Hash) { return $false } }; return $true }
$Ablage = "$env:LOCALAPPDATA\ZWEITAKT-Launcher-Test"; function Automatik([bool]$an) { New-Item -ItemType Directory -Force $Ablage | Out-Null; Set-Content "$Ablage\launcher.json" ('{"automatik":' + "$an".ToLower() + '}') }          # ab Werk an
function Entferne([string]$ort) { $null = Launcher $L2 "/uninstall /still /test `"/ordner=$ort`""; Remove-Item -Recurse -Force $ort -ErrorAction SilentlyContinue; Remove-Item -Recurse -Force $Ablage -ErrorAction SilentlyContinue }
function Version { (Get-ItemProperty $Eintrag -ErrorAction SilentlyContinue).DisplayVersion }

Write-Host '== Still: neu, laeuft gerade, Update, Reparatur, Umzug, Entfernen'
Pruefe 'neu installiert (Code 0)' ((Launcher $L1 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage1`"") -eq 0); Pruefe 'alle Dateien gleich' (@(Gleich '1') -notcontains $false)
Pruefe 'Eintrag in Windows 9.9.1' ((Version) -eq '9.9.1'); Pruefe 'Symbole auf Desktop und im Startmenue' ((Test-Path $Desktop) -and (Test-Path $Start))
Pruefe 'Symbol oeffnet den Launcher' ((New-Object -ComObject WScript.Shell).CreateShortcut($Desktop).TargetPath -eq "$Ziel\ZWEITAKT-Launcher.exe")
Set-Content "$Ziel\spiel\meine Notiz.txt" 'bleibt'
$spiel = Start-Process "$Ziel\spiel\ZweitaktHeimsheim.exe" '60' -PassThru; Start-Sleep 1; Pruefe 'laufendes Spiel wird erkannt (Code 3)' ((Launcher $L2 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage2`"") -eq 3); $spiel.Kill(); $spiel.WaitForExit()
Pruefe 'aktualisiert (Code 0)' ((Launcher $L2 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage2`"") -eq 0); Pruefe 'alle Dateien neu' (@(Gleich '2') -notcontains $false); Pruefe 'eigene Datei noch da' (Test-Path "$Ziel\spiel\meine Notiz.txt"); Pruefe 'Spielstand noch da' (Test-Path "$Stand\spielstand.json"); Pruefe 'Eintrag in Windows 9.9.2' ((Version) -eq '9.9.2')
$m = [regex]::Matches((Get-Content "$Ergebnis\protokoll.txt" -Raw), 'Vom alten Spiel .*bernommen: (\d+) von (\d+)') | Select-Object -Last 1; Pruefe "das meiste kam vom alten Spiel ($(if ($m) { $m.Groups[1].Value + ' von ' + $m.Groups[2].Value } else { 'keine Angabe' }))" ($m -and [int]$m.Groups[1].Value -ge 0.8 * [int]$m.Groups[2].Value); Pruefe 'neuer Launcher liegt im Ordner' ((Get-Item "$Ziel\ZWEITAKT-Launcher.exe").VersionInfo.FileVersion -like '3.0.1*')
$f = [IO.File]::OpenWrite("$Ziel\spiel\ZweitaktHeimsheim.pck"); $f.Position = 40000000; $f.WriteByte(7); $f.WriteByte(9); $f.Close(); Pruefe 'Datei ist beschaedigt' (@(Gleich '2') -contains $false)
Pruefe 'repariert (Code 0)' ((Launcher "$Ziel\ZWEITAKT-Launcher.exe" "/still /test /reparieren `"/quelle=$W\ablage2`"") -eq 0); Pruefe 'alle Dateien wieder heil' (@(Gleich '2') -notcontains $false)
New-Item -ItemType Directory -Force $Neben | Out-Null; Set-Content "$Neben\fremd.txt" 'x'; Remove-Item "$Ziel\spiel\meine Notiz.txt", "$Ziel\spiel\gestartet.txt" -ErrorAction SilentlyContinue   # fremde Dateien laesst der Launcher liegen
Pruefe 'umgezogen (Code 0)' ((Launcher "$Ziel\ZWEITAKT-Launcher.exe" "/still /test `"/umziehen=$Neben`"") -eq 0); Pruefe 'Spiel heil am neuen Ort, alter Ordner weg' ((@(Gleich '2' "$Neben\ZweitaktHeimsheim") -notcontains $false) -and -not (Test-Path $Ziel))
Pruefe 'entfernen startet aus dem Spielordner' ((Launcher "$Neben\ZweitaktHeimsheim\ZWEITAKT-Launcher.exe" '/uninstall /still /test') -eq 0)
for ($i = 0; $i -lt 60 -and (Test-Path "$Neben\ZweitaktHeimsheim"); $i++) { Start-Sleep -Milliseconds 500 }
Pruefe 'Ordner ist weg, fremde Datei bleibt' (-not (Test-Path "$Neben\ZweitaktHeimsheim") -and (Test-Path "$Neben\fremd.txt")); Pruefe 'Eintrag und Symbole sind weg' (-not (Test-Path $Eintrag) -and -not (Test-Path $Desktop) -and -not (Test-Path $Start)); Pruefe 'Spielstand bleibt' (Test-Path "$Stand\spielstand.json")
Pruefe 'ohne Installation: Code 1' ((Launcher $L2 "/uninstall /still /test `"/ordner=$Ziel`"") -eq 1)

Write-Host '== Wege, auf denen ein Freund kein Aktualisieren sieht'
# a) Nur der alte Installer 0.1: Spiel liegt direkt im Ordner. Einmal kennt Windows den Eintrag, einmal gibt es nur noch das Symbol auf dem Desktop. Der Launcher bekommt keinen Ordner gesagt
function Alt01([string]$ort) { New-Item -ItemType Directory -Force $ort | Out-Null; Copy-Item "$W\spiel1\*" $ort -Recurse; Set-Content "$ort\ZWEITAKT-Setup.exe" 'alt'; $n = Get-ChildItem $ort -Recurse -File | ForEach-Object { $_.FullName.Substring($ort.Length + 1).Replace('\', '/') }
    Set-Content "$ort\.zweitakt.json" (@{ format = 1; version = '0.1.1'; exe = 'ZweitaktHeimsheim.exe'; dateien = @($n); desktop = $true; startmenue = $true } | ConvertTo-Json); (Get-Item "$ort\.zweitakt.json" -Force).Attributes = 'Hidden' }
$Alt = "$env:SystemDrive\Altes Übung\Mein Moped"; Alt01 $Alt; New-Item -Force $Eintrag | Out-Null; Set-ItemProperty $Eintrag InstallLocation $Alt; Set-ItemProperty $Eintrag DisplayIcon "$Alt\ZweitaktHeimsheim.exe"
Pruefe 'a) alter Installer, Eintrag in Windows: gefunden und aktualisiert' ((Launcher $L2 "/still /test `"/quelle=$W\ablage2`"") -eq 0 -and (@(Gleich '2' $Alt) -notcontains $false) -and -not (Test-Path "$Alt\ZweitaktHeimsheim.pck")); Entferne $Alt
Alt01 $Alt; Remove-Item -Recurse $Eintrag -ErrorAction SilentlyContinue; $k = (New-Object -ComObject WScript.Shell).CreateShortcut($Desktop); $k.TargetPath = "$Alt\ZweitaktHeimsheim.exe"; $k.Save()
Pruefe 'a) nur noch das Symbol auf dem Desktop: gefunden und aktualisiert' ((Launcher $L2 "/still /test `"/quelle=$W\ablage2`"") -eq 0 -and (@(Gleich '2' $Alt) -notcontains $false)); Pruefe 'a) Symbol oeffnet jetzt den Launcher' ((New-Object -ComObject WScript.Shell).CreateShortcut($Desktop).TargetPath -eq "$Alt\ZWEITAKT-Launcher.exe"); Entferne $Alt
# b) Kopierter Ordner: der Explorer laesst versteckte Dateien auf dem Weg gern liegen. Kein Eintrag, kein Symbol, kein Beleg, nur der Ordner in Downloads
Pruefe 'b) Vorlage installiert' ((Launcher $L1 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage1`"") -eq 0); $Kopie = "$env:USERPROFILE\Downloads\Zweitakt vom Kollegen"; & robocopy $Ziel $Kopie /E /XA:H | Out-Null; $global:LASTEXITCODE = 0; Entferne $Ziel
Pruefe 'b) Kopie in Downloads: gefunden und aktualisiert' ((Launcher $L2 "/still /test `"/quelle=$W\ablage2`"") -eq 0 -and (@(Gleich '2' $Kopie) -notcontains $false)); Pruefe 'b) Kopie ist jetzt richtig eingetragen' ((Get-ItemProperty $Eintrag -ErrorAction SilentlyContinue).InstallLocation -eq $Kopie)
Pruefe 'b) als Version 9.9.1 erkannt' ((Get-Content "$Ergebnis\protokoll.txt" -Raw) -match 'Kopie angenommen: Version 9\.9\.1'); Entferne $Kopie

Write-Host '== Alle Seiten als Bild'
Pruefe 'Bildprobe (Code 0)' ((Launcher $L1 "/test `"/bilder=$Ergebnis\seiten`"") -eq 0); Pruefe 'mindestens 12 Bilder' ((Get-ChildItem "$Ergebnis\seiten" -Filter *.png -ErrorAction SilentlyContinue).Count -ge 12)

Write-Host '== Oberflaeche von Hand: klicken wie ein Mensch, laden von einem langsamen Server mit einem Abriss'
try { Set-DisplayResolution -Width 1920 -Height 1080 -Force -ErrorAction Stop | Out-Null } catch { Write-Host '  (Aufloesung bleibt)' }
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
$A = [System.Windows.Automation.AutomationElement]; $T = [System.Windows.Automation.TreeScope]; New-Item -ItemType Directory -Force "$Ergebnis\bildschirm" | Out-Null
function Foto([string]$name) { try { $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i = [System.Drawing.Bitmap]::new($b.Width, $b.Height); $g = [System.Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size); $i.Save("$Ergebnis\bildschirm\$name.png"); $g.Dispose(); $i.Dispose() } catch { Write-Host "  (kein Bildschirmfoto: $_)" } }
function Knopf([string]$name, [int]$sekunden, [switch]$gerollt) {      # -gerollt: darf in einer langen Seite weiter unten stehen, ohne gerade zu sehen zu sein
    $n = [System.Windows.Automation.PropertyCondition]::new($A::NameProperty, $name); $letzter = ''   # die Uhr darf nicht $t heissen: PowerShell unterscheidet $t und $T nicht
    for ($uhr = [Diagnostics.Stopwatch]::StartNew(); $uhr.Elapsed.TotalSeconds -lt $sekunden; Start-Sleep -Milliseconds 150) {
        foreach ($i in (Get-Process | Where-Object { $_.ProcessName -like 'ZWEITAKT-Launcher*' }).Id) { try {
            foreach ($f in $A::RootElement.FindAll($T::Children, [System.Windows.Automation.PropertyCondition]::new($A::ProcessIdProperty, $i))) { $alle = @($f.FindAll($T::Descendants, $n)); [array]::Reverse($alle)
                foreach ($k in $alle) { if ($k.Current.IsEnabled -and ($gerollt -or -not $k.Current.IsOffscreen) -and $k.Current.ControlType -in [System.Windows.Automation.ControlType]::Button, [System.Windows.Automation.ControlType]::RadioButton) { return $k } } }
        } catch { $letzter = " ($_)" } } }
    throw "Knopf '$name' kam nicht$letzter"
}
function Klick($k) { $m = $null; if ($k.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$m)) { $m.Invoke() } elseif ($k.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$m)) { $m.Select() } else { throw "'$($k.Current.Name)' laesst sich nicht druecken" } }
function Gibt([string]$name) { try { $null = Knopf $name 1; return $true } catch { return $false } }
function Zu { Get-Process | Where-Object { $_.ProcessName -like 'ZWEITAKT-Launcher*' } | ForEach-Object { try { $_.Kill(); $null = $_.WaitForExit(5000) } catch { } } }
function Warte([scriptblock]$was, [int]$sekunden) { for ($uhr = [Diagnostics.Stopwatch]::StartNew(); $uhr.Elapsed.TotalSeconds -lt $sekunden; Start-Sleep -Milliseconds 300) { if (& $was) { return $true } }; return $false }
function Zeilen { try { Get-Content "$Ergebnis\protokoll_fenster.txt" -Raw -ErrorAction Stop } catch { '' } }
function Server([string]$ablage, [string[]]$mehr) { Start-Process python (@('installer/werkzeug/testserver.py', "`"$ablage`"", '8765') + $mehr) -PassThru -RedirectStandardOutput "$Ergebnis\server_$(Split-Path $ablage -Leaf).txt" -WindowStyle Hidden; for ($i = 0; $i -lt 50; $i++) { try { [System.Net.Sockets.TcpClient]::new('127.0.0.1', 8765).Dispose(); break } catch { Start-Sleep -Milliseconds 200 } } }
function Fenster([string]$exe, [string]$werte) { Start-Process $exe "/test /quelle=http://127.0.0.1:8765 $werte `"/protokoll=$Ergebnis\protokoll_fenster.txt`"" -PassThru }
# Wie viele Downloads laufen zugleich? Der Testserver zaehlt mit. Eigener Lauf ohne Abriss und ohne Pause, denn danach zaehlt er alte Leitungen kurz mit
$server = Server "$W\ablage1" @('--mbs=20')
$code = Launcher $L1 "/still /test `"/ordner=$Ziel`" /quelle=http://127.0.0.1:8765"; $server.Kill(); $server.WaitForExit()
$zugleich = [int]((Select-String -LiteralPath "$Ergebnis\server_ablage1.txt" -Pattern '^--- gleichzeitig: (\d+)$' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value } | Measure-Object -Maximum).Maximum)
Pruefe 'still vom Server installiert (Code 0)' ($code -eq 0); Pruefe "laedt mit mehreren Leitungen, hoechstens 6 ($zugleich gezaehlt)" ($zugleich -ge 3 -and $zugleich -le 6); Pruefe 'wieder entfernt' ((Launcher $L1 "/uninstall /still /test `"/ordner=$Ziel`"") -eq 0)
# c) Das Netz macht Aerger: jeder Weg einzeln auf echtem Windows, dann ein Server, der beim ersten Mal schweigt oder einen Fehler schickt
foreach ($weg in 'Windows', 'Direkt', 'Curl') { $server = Server "$W\ablage1" @(); $code = Launcher $L1 "/still /test /weg=$weg `"/ordner=$Ziel`" /quelle=http://127.0.0.1:8765"; $server.Kill(); $server.WaitForExit(); Pruefe "c) alles nur ueber den Weg $weg geladen" ($code -eq 0 -and (@(Gleich '1') -notcontains $false) -and (Get-Content "$Ergebnis\protokoll.txt" -Raw) -match "manifest.json über Weg $weg in"); Entferne $Ziel }
foreach ($fall in '--fall=haengt', '--fall=403', '--fall=webseite') { $server = Server "$W\ablage1" @($fall, '--fallzahl=1'); $code = Launcher $L1 "/still /test `"/ordner=$Ziel`" /quelle=http://127.0.0.1:8765"; $server.Kill(); $server.WaitForExit(); Pruefe "c) Server mit $fall`: der naechste Weg klappt" ($code -eq 0); Entferne $Ziel }

$p = $null; Automatik $false; $server = Server "$W\ablage1" @('--mbs=6', '--abriss=14'); $p = Fenster $L1 "/ohnedesktop `"/ordner=$Ziel`""
try {
    Start-Sleep -Milliseconds 900; Foto '1_auftakt'; $k = Knopf 'Installieren' 60; Start-Sleep 2; Foto '2_installieren'; Klick $k; $null = Knopf 'Ordner wählen' 15; Start-Sleep 1; Foto '2b_ordner'; Klick (Knopf 'Installieren' 10)
    $k = Knopf 'Pause' 20; Start-Sleep 2; Foto '3_laden'; Klick $k; $k = Knopf 'Weiter' 10; Start-Sleep 1; Foto '4_pause'; Klick $k; Start-Sleep 2; Foto '5_laden'
    $null = Knopf 'Spielen' 120; Start-Sleep 2; Foto '6_fertig'; Pruefe 'mit Fenster installiert' (@(Gleich '1') -notcontains $false); Pruefe 'kein Desktop-Symbol, wie gewuenscht' (-not (Test-Path $Desktop))
    foreach ($s in 'Garage', 'Neuigkeiten', 'Downloads', 'Einstellungen') { Klick (Knopf $s 10); Start-Sleep 2; Foto "7_$($s.ToLower())" }
    Set-Clipboard 'leer'; Klick (Knopf 'Bericht kopieren' 10 -gerollt); Start-Sleep 1; $b = Get-Clipboard -Raw; Set-Content "$Ergebnis\bericht.txt" $b -Encoding utf8; Pruefe 'Bericht ist in der Zwischenablage' ($b -match 'ZWEITAKT-Launcher 3\.0\.0' -and $b -match 'Installiert: 9\.9\.1'); Pruefe 'Bericht ohne Benutzername, PC-Name und Ordner' ($b -notmatch "(?i)\b$([regex]::Escape($env:USERNAME))\b" -and $b -notmatch [regex]::Escape($env:COMPUTERNAME) -and $b -notmatch 'Mein Zweitakt')
    Klick (Knopf 'Start' 10); $null = Knopf 'Spielen' 10; Klick (Knopf 'Nach Updates suchen' 10); Start-Sleep 2; Foto '8_nichts_neues'; Pruefe 'Suchen ohne Neues: weiter Spielen' (Gibt 'Spielen')
    if ((Zeilen) -match 'Fenster da nach (\d+) ms') { Pruefe "Fenster war nach $($Matches[1]) ms da" ([int]$Matches[1] -lt 4000) }      # auf dem Baurechner, ohne Grafikkarte und beim allerersten Start
    # d) Der Launcher bleibt offen, inzwischen kommt eine neue Version heraus
    $server.Kill(); $server.WaitForExit(); $server = Server "$W\ablage2" @(); Klick (Knopf 'Nach Updates suchen' 10); $null = Knopf 'Aktualisieren' 40; Pruefe 'd) Launcher war offen, nach Suchen steht Aktualisieren da' $true; Start-Sleep 2; Foto '9_aktualisieren'
    Pruefe 'd) erst mal spielen geht' (Gibt 'Erst mal spielen'); Zu
    $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; Pruefe 'e) installierter alter Launcher erneuert sich' (Warte { (Get-Item "$Ziel\ZWEITAKT-Launcher.exe" -ErrorAction SilentlyContinue).VersionInfo.FileVersion -like '3.0.1*' } 60); $k = Knopf 'Aktualisieren' 60; Start-Sleep 6; $k = Knopf 'Aktualisieren' 30; Klick $k; $null = Knopf 'Spielen' 90; Start-Sleep 1; Foto '10_aktualisiert'; Pruefe 'mit Fenster aktualisiert' (@(Gleich '2') -notcontains $false); Zu; Entferne $Ziel
    # d) Ab Werk ohne einen einzigen Klick
    Pruefe 'd) alte Version steht bereit' ((Launcher $L1 "/still /test `"/ordner=$Ziel`" `"/quelle=$W\ablage1`"") -eq 0); Remove-Item "$Ablage\launcher.json" -ErrorAction SilentlyContinue; $p = Fenster $L2 "`"/ordner=$Ziel`""; $null = Knopf 'Später' 60; Foto '11_von_selbst'; Pruefe 'd) aktualisiert sich ohne Klick' (Warte { (Version) -eq '9.9.2' } 90); Pruefe 'd) Leiste war vorher zu sehen, erst dann ging es los' ((Zeilen) -match 'Fenster da nach[\s\S]*geht von selbst los'); $null = Knopf 'Spielen' 30; Pruefe 'd) alle Dateien neu' (@(Gleich '2') -notcontains $false); Zu
    # Die Kopie kommt von $LAlt: $L1 hat sich weiter oben schon selbst durch den neuen ersetzt
    # e) Die Datei des Launchers ist festgehalten, wie von OneDrive oder einem Virenschutz: der neue laeuft aus der eigenen Ablage, auch beim naechsten Doppelklick
    # Automatik an wie ab Werk: nur dann startet sich der Launcher von selbst neu. Danach aus: dann bietet er "Neu starten" an
    Automatik $true; $fest = "$W\fest\ZWEITAKT-Launcher (1).exe"; New-Item -ItemType Directory -Force "$W\fest" | Out-Null; Copy-Item $LAlt $fest; $h = [IO.File]::Open($fest, 'Open', 'Read', 'Read'); Pruefe 'e) die festgehaltene Datei ist wirklich die alte' ((Get-Item $fest).VersionInfo.FileVersion -like '3.0.0*'); $p = Fenster $fest "`"/ordner=$Ziel`""
    Pruefe 'e) Launcher festgehalten: der neue startet aus der Ablage' (Warte { Get-Process ZWEITAKT-Launcher -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Ablage\neu\3.0.1\*" } } 90); $null = Knopf 'Spielen' 60; Zu; $p = Fenster $fest "`"/ordner=$Ziel`""; Pruefe 'e) naechster Doppelklick auf die alte Datei: wieder der neue' (Warte { Get-Process ZWEITAKT-Launcher -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Ablage\neu\3.0.1\*" } } 40); $null = Knopf 'Spielen' 60
    Zu; Automatik $false; Remove-Item -Recurse -Force "$Ablage\neu" -ErrorAction SilentlyContinue; $p = Fenster $fest "`"/ordner=$Ziel`""; Klick (Knopf 'Neu starten' 60); Pruefe 'e) ohne Automatik: Neu starten bringt den neuen' (Warte { Get-Process ZWEITAKT-Launcher -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Ablage\neu\3.0.1\*" } } 40); $null = Knopf 'Spielen' 60
    # Ein zweiter, aelterer Launcher mit anderem Namen geht nicht noch einmal auf
    $h.Dispose(); $zweiter = "$W\fest\ZWEITAKT-Launcher (2).exe"; Copy-Item $L2 $zweiter; $p = Fenster $zweiter "`"/ordner=$Ziel`""; Pruefe 'zweiter Launcher holt nur den ersten nach vorn' ($p.WaitForExit(20000)); Zu
    $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; Klick (Knopf 'Spielen' 60); Pruefe 'Launcher schliesst sich' ($p.WaitForExit(75000)); Pruefe 'Spiel wurde gestartet' (Test-Path "$Ziel\spiel\gestartet.txt"); Pruefe 'Spiel weiss, wo der Launcher liegt' ((Get-Content "$Ziel\spiel\gestartet.txt" -Raw -ErrorAction SilentlyContinue) -match "^--\|--launcher=$([regex]::Escape("$Ziel\ZWEITAKT-Launcher.exe"))\|--weg=normal(\|--grafikspeicher=\d+)?\s*$"); Remove-Item "$Ziel\spiel\gestartet.txt", "$Ziel\spiel\starts.txt" -ErrorAction SilentlyContinue
    # f) Das Spiel geht beim Laden aus. Der normale Weg ging gerade eben noch: beim ersten Mal nur "Nochmal starten", danach nimmt jeder Klick den naechsten Weg, und der, der ging, bleibt
    Set-Content "$Ziel\spiel\kaputt.txt" 'normal, sicher'; $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; Klick (Knopf 'Spielen' 60); $k = Knopf 'Nochmal starten' 30; Start-Sleep 1; Foto '12_startproblem_0'; Klick $k; Start-Sleep 3; $k = Knopf 'Anders starten' 30; Start-Sleep 1; Foto '12_startproblem'; Klick $k; Start-Sleep 3; $k = Knopf 'Anders starten' 30; Start-Sleep 1; Foto '12_startproblem_2'; Klick $k
    Pruefe 'f) mit Direct3D 12 laeuft es, der Launcher geht zu' ($p.WaitForExit(75000)); $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; Klick (Knopf 'Spielen' 60); $null = $p.WaitForExit(75000); $s = @(Get-Content "$Ziel\spiel\starts.txt" -Encoding utf8); $s | ForEach-Object { Write-Host "    $_" }
    Pruefe 'f) zweimal normal, dann sicher ohne Overlays, dann Direct3D 12, danach gleich Direct3D 12' ($s.Count -eq 5 -and $s[0] -match '\|--weg=normal\|' -and $s[1] -match '\|--weg=normal\|' -and $s[1] -notmatch '--frisch' -and $s[2] -match '\|--weg=sicher\|--frisch.*\|~implicit~$' -and $s[3] -match '^--rendering-driver\|d3d12\|--\|.*\|--weg=d3d12\|--frisch' -and $s[4] -match '^--rendering-driver\|d3d12\|--\|.*\|--weg=d3d12\|' -and $s[4] -notmatch '--frisch')
    # f) Das Fenster vom Spiel steht beim Laden: Der Launcher sagt daneben, dass es weitergeht. Das ist kein Fehler, der Weg bleibt
    Remove-Item "$Ziel\spiel\kaputt.txt", "$Ziel\spiel\starts.txt"; Set-Content "$Ziel\spiel\steht.txt" '14'; $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; Klick (Knopf 'Spielen' 60)
    Pruefe 'f) Hinweis, waehrend das Bild steht' (Warte { $A::RootElement.FindFirst($T::Children, [System.Windows.Automation.PropertyCondition]::new($A::NameProperty, 'ZWEITAKT lädt')) } 25); Foto '12_es_geht_weiter'; Pruefe 'f) danach geht der Launcher zu' ($p.WaitForExit(75000)); Pruefe 'f) der Launcher merkt sich, wie der Start lief' ((Get-Content "$Ablage\starts.json" -Raw -ErrorAction SilentlyContinue) -match '"menue":\s*true')
    Remove-Item "$Ziel\spiel\steht.txt", "$Ziel\spiel\starts.txt", "$Ziel\spiel\gestartet.txt" -ErrorAction SilentlyContinue
    $server.Kill(); $server.WaitForExit(); $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" ''; $null = Knopf 'Spielen' 60; Start-Sleep 12; Foto '13_ohne_internet'; Pruefe 'ohne Server geht Spielen trotzdem' (Gibt 'Spielen'); Pruefe 'ohne Server steht der Grund da' ((Zeilen) -match 'Diagnose: '); Zu
    $p = Fenster "$Ziel\ZWEITAKT-Launcher.exe" '/uninstall'; $k = Knopf 'Entfernen' 60; Start-Sleep 1; Foto '14_entfernen'; Klick $k; Start-Sleep 4; Foto '15_entfernt'; Pruefe 'mit Fenster entfernt' (Warte { -not (Test-Path $Ziel) } 20); Klick (Knopf 'Schließen' 10)
} catch { Foto '99_abbruch'; Pruefe "Oberflaeche: $_" $false } finally { Zu; foreach ($x in $p, $server) { if ($x -and -not $x.HasExited) { $x.Kill() } } }

Copy-Item $L1 "$Ergebnis\ZWEITAKT-Launcher.exe"; Remove-Item -Recurse -Force $W -ErrorAction SilentlyContinue; Remove-Item -Recurse -Force "$env:SystemDrive\Spiele Übung", "$env:SystemDrive\Altes Übung" -ErrorAction SilentlyContinue
if ($fehler.Count) { Write-Host "`n$($fehler.Count) Fehler:`n - $($fehler -join "`n - ")" -ForegroundColor Red; exit 1 }; Write-Host "`nAlles gut."
