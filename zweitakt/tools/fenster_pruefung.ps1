# Fensterpruefung auf echtem Windows: Drueckt wirklich die Windows-Taste, nimmt dem Spiel den Fokus weg, schiebt die Maus ueber den Fensterrand hinaus und misst, wie schnell Fenster und Prozess beim Beenden weg sind.
# Es laeuft game/dev/fenster_probe.gd: die echte Oberflaeche mit core/fokus.gd, startklar.gd, einmal.gd und schluss.gd, aber ohne Stadt. Was die Stadt beim Beenden kostet, misst game/dev/test_ende.gd.
# Aufruf:  pwsh tools/fenster_pruefung.ps1 -Godot <Godot.exe> -Projekt <ordner mit project.godot> [-Ergebnis fenster-ergebnis]
# Der Rechner bei GitHub hat nur EINEN Bildschirm. Der zweite wird deshalb nur zum Teil geprueft: Maus aus dem Fenster heraus an jede Stelle des Schirms, und der Fang (ClipCursor) ist nachweislich aufgehoben.
param([Parameter(Mandatory)][string]$Godot, [Parameter(Mandatory)][string]$Projekt, [string]$Ergebnis = 'fenster-ergebnis')
$ErrorActionPreference = 'Stop'; $Godot = (Resolve-Path $Godot).Path; $Projekt = (Resolve-Path $Projekt).Path; New-Item -ItemType Directory -Force $Ergebnis | Out-Null; $Ergebnis = (Resolve-Path $Ergebnis).Path
$fehler = [System.Collections.Generic.List[string]]::new(); $hinweise = [System.Collections.Generic.List[string]]::new(); $gut = [System.Collections.Generic.List[string]]::new(); $werte = [System.Collections.Generic.List[string]]::new()
function Pruefe([string]$was, [bool]$ok, [string]$info = '') { if ($ok) { Write-Host "  gut     $was  $info"; $gut.Add($was) } else { Write-Host "  FEHLER  $was  $info" -ForegroundColor Red; $fehler.Add("$was  $info") } }
function Hinweis([string]$was) { Write-Host "  Hinweis $was" -ForegroundColor Yellow; $hinweise.Add($was) }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Text;
public static class W {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Re, U; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] struct K { public ushort vk, sc; public uint fl, t; public IntPtr x; }
  [StructLayout(LayoutKind.Sequential)] struct M { public int dx, dy; public uint d, fl, t; public IntPtr x; }
  [StructLayout(LayoutKind.Explicit)] struct U { [FieldOffset(0)] public M m; [FieldOffset(0)] public K k; }
  [StructLayout(LayoutKind.Sequential)] struct I { public uint art; public U u; }
  [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, I[] i, int s);
  [DllImport("user32.dll")] static extern uint MapVirtualKey(uint c, uint t);
  [DllImport("user32.dll")] public static extern bool GetClipCursor(out R r);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out P p);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool an);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public static string Klasse(IntPtr h) { var s = new StringBuilder(200); GetClassName(h, s, 200); return s.ToString(); }
  public static uint Taste(ushort vk, bool an) { var i = new I[1]; i[0].art = 1; i[0].u.k.vk = vk; i[0].u.k.sc = (ushort)MapVirtualKey(vk, 0); i[0].u.k.fl = (an ? 0u : 2u) | (vk == 0x5B ? 1u : 0u); return SendInput(1, i, Marshal.SizeOf(typeof(I))); }
  public static uint Maus(uint fl) { var i = new I[1]; i[0].art = 0; i[0].u.m.fl = fl; return SendInput(1, i, Marshal.SizeOf(typeof(I))); }
  public static bool Vorn(IntPtr h) { uint p; uint a = GetWindowThreadProcessId(GetForegroundWindow(), out p), b = GetCurrentThreadId(); AttachThreadInput(b, a, true); SetForegroundWindow(h); AttachThreadInput(b, a, false); return GetForegroundWindow() == h; }
}
'@
$null = [W]::SetProcessDPIAware(); $schirm = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$vx = [W]::GetSystemMetrics(76); $vy = [W]::GetSystemMetrics(77); $vb = [W]::GetSystemMetrics(78); $vh = [W]::GetSystemMetrics(79)
$WIN = 0x5B; $ESC = 0x1B; $ALT = 0x12; $TAB = 0x09; $F4 = 0x73; $W_ = 0x57
function Foto([string]$name) { try { $i = [System.Drawing.Bitmap]::new($schirm.Width, $schirm.Height); $g = [System.Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($schirm.Location, [System.Drawing.Point]::Empty, $schirm.Size); $i.Save("$Ergebnis\$name.png"); $g.Dispose(); $i.Dispose() } catch { Hinweis "Kein Foto ${name}: $_" } }
function Tipp([int]$vk) { $null = [W]::Taste($vk, $true); Start-Sleep -Milliseconds 40; $null = [W]::Taste($vk, $false) }
function Klick([int]$x, [int]$y) { $null = [W]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 60; $null = [W]::Maus(2); Start-Sleep -Milliseconds 60; $null = [W]::Maus(4) }
# frei = Windows haelt die Maus in keinem Rechteck fest
function Frei { $r = [W+R]::new(); $null = [W]::GetClipCursor([ref]$r); return $r.L -le $vx -and $r.T -le $vy -and $r.Re -ge $vx + $vb -and $r.U -ge $vy + $vh }
function Zeilen([string]$datei) { if (-not (Test-Path $datei)) { return @() }; $f = [IO.FileStream]::new($datei, 'Open', 'Read', 'ReadWrite,Delete'); $l = [IO.StreamReader]::new($f); $t = $l.ReadToEnd(); $l.Dispose(); return @($t -split "`r?`n") }
# letzte Zustandszeile der Probe als Tabelle
function Stand($s) { $z = @(Zeilen $s.log | Where-Object { $_ -match '^\[P\] \d+ vorn=' }); $h = @{}; if ($z.Count) { foreach ($t in ($z[-1] -split ' ')) { if ($t -match '^(\w+)=(.*)$') { $h[$Matches[1]] = $Matches[2] } } }; return $h }
function Warte([scriptblock]$was, [int]$ms = 4000) { $u = [Diagnostics.Stopwatch]::StartNew(); while ($u.ElapsedMilliseconds -lt $ms) { if (& $was) { return [int]$u.ElapsedMilliseconds }; Start-Sleep -Milliseconds 5 }; return -1 }
function Starte([string]$name, [string]$schalter) {
    $s = @{ name = $name; log = "$Ergebnis\$name.txt"; hwnd = [IntPtr]::Zero }; Remove-Item $s.log -ErrorAction SilentlyContinue
    $s.p = Start-Process $Godot "--path `"$Projekt`" $script:Treiber --log-file `"$($s.log)`" --position 60,60 --resolution 640x400 --script res://dev/fenster_probe.gd -- $schalter" -PassThru; $null = $s.p.Handle
    $null = Warte { $s.p.HasExited -or (Zeilen $s.log) -match '^\[P\] bereit' } 90000
    $b = @(Zeilen $s.log | Where-Object { $_ -match '^\[P\] bereit' }); if ($b.Count -and $b[0] -match 'hwnd=(\d+)') { $s.hwnd = [IntPtr][long]$Matches[1]; $s.da = $true; $s.bereit = $b[0] } else { $s.da = $false }
    return $s
}
# Spiel nach vorn und in die Fahrt. Holt sich das Fenster den Fokus beim Start nicht selbst (Windows verbietet das manchmal), hilft die Probe nach
function Vorne($s) { foreach ($i in 1..5) { if ([W]::GetForegroundWindow() -eq $s.hwnd) { return $true }; $null = [W]::Vorn($s.hwnd); Start-Sleep -Milliseconds 300 }; return [W]::GetForegroundWindow() -eq $s.hwnd }
function InFahrt($s) {
    if ([W]::GetForegroundWindow() -ne $s.hwnd) { $null = [W]::Vorn($s.hwnd); Start-Sleep -Milliseconds 700 }
    if ((Stand $s).schirm -ne 'keiner') { Tipp $ESC; Start-Sleep -Milliseconds 700 }
    if ((Stand $s).maus -ne 'gefangen') { $r = [W+R]::new(); $null = [W]::GetWindowRect($s.hwnd, [ref]$r); Klick ([int](($r.L + $r.Re) / 2)) ([int](($r.T + $r.U) / 2)); Start-Sleep -Milliseconds 500 }
    $null = Warte { $t = Stand $s; $t.maus -eq 'gefangen' -and $t.vorn -eq '1' }; $t = Stand $s; return $t.maus -eq 'gefangen' -and $t.schirm -eq 'keiner'
}
# Zeit bis Fenster weg und Prozess weg. $wie: x = Schliessen-Knopf, altf4
function Schliesse($s, [string]$wie) {
    # Alt+F4 nur, wenn das Spiel wirklich vorn ist: sonst macht es das Fenster zu, in dem diese Pruefung laeuft
    if ($wie -eq 'altf4' -and -not (Vorne $s)) { Hinweis "$($s.name): Spiel nicht vorn, Schliessen-Knopf statt Alt+F4"; $wie = 'x' }
    $u = [Diagnostics.Stopwatch]::StartNew(); if ($wie -eq 'altf4') { $null = [W]::Taste($ALT, $true); $null = [W]::Taste($F4, $true); $null = [W]::Taste($F4, $false); $null = [W]::Taste($ALT, $false) } else { $null = [W]::PostMessage($s.hwnd, 0x10, [IntPtr]::Zero, [IntPtr]::Zero) }
    $f = -1; while ($u.ElapsedMilliseconds -lt 15000) { if ($f -lt 0 -and (-not [W]::IsWindow($s.hwnd) -or -not [W]::IsWindowVisible($s.hwnd) -or [W]::IsIconic($s.hwnd))) { $f = [int]$u.ElapsedMilliseconds }; if ($s.p.HasExited) { break }; Start-Sleep -Milliseconds 2 }
    $p = [int]$u.ElapsedMilliseconds; if ($f -lt 0) { $f = $p }; $ende = $s.p.HasExited; if (-not $ende) { $s.p.Kill() }
    return @{ fenster = $f; prozess = $p; ende = $ende; code = $(if ($ende) { $s.p.ExitCode } else { -1 }) }
}
function Endwerte([string]$was, $e, [int]$grenze = 1500) { $werte.Add("| $was | $($e.fenster) ms | $($e.prozess) ms |"); Pruefe "$was`: Fenster unter 0,3 s weg" ($e.fenster -lt 300) "$($e.fenster) ms"; Pruefe "$was`: Prozess unter $($grenze / 1000) s weg, ohne Fehler" ($e.ende -and $e.prozess -lt $grenze -and $e.code -eq 0) "$($e.prozess) ms, Rueckgabe $($e.code)" }

# Der Fensterteil haengt nicht am Grafikweg. Genommen wird der erste, der auf diesem Rechner ohne Grafikkarte ein Bild bringt
Write-Host '== Grafikweg'; $script:Treiber = ''
foreach ($t in '--rendering-driver opengl3_angle', '--rendering-driver d3d12', '--rendering-driver opengl3') { $script:Treiber = $t; $s = Starte 'grafikweg' '--modus=fenster --zahl=1'; if ($s.da) { Write-Host "  $t  $($s.bereit)"; $null = Schliesse $s 'x'; break }; if (-not $s.p.HasExited) { $s.p.Kill() }; $script:Treiber = '' }
if (-not $script:Treiber) { Zeilen "$Ergebnis\grafikweg.txt" | Select-Object -Last 30 | Write-Host; throw 'Die Probe laeuft auf diesem Rechner mit keinem Grafikweg' }
Write-Host "  Bildschirm $($schirm.Width)x$($schirm.Height), gesamt $vb x $vh ab $vx,$vy"; $zahl = 1

foreach ($modus in 'voll', 'fenster', 'exklusiv') { foreach ($lage in 'allein', 'freunde') {
    if ($modus -eq 'exklusiv' -and $lage -eq 'freunde') { continue }
    $n = "$modus $lage"; Write-Host "== $n"; $zahl++; $s = Starte "$modus`_$lage" "--modus=$modus --zahl=$zahl $(if ($lage -eq 'freunde') { '--freunde' })"
    if (-not $s.da) { Pruefe "$n`: startet" $false; if (-not $s.p.HasExited) { $s.p.Kill() }; continue }
    $frueher = @(Zeilen $s.log | Where-Object { $_ -match '^\[P\] geladen (\d+)' }); Pruefe "$n`: Spielstand vom letzten Mal ist da" ($frueher.Count -gt 0 -and $frueher[0] -eq "[P] geladen $($zahl - 1)") ($frueher -join ' ')
    Pruefe "$n`: beim Fahren ist die Maus gefangen" ((InFahrt $s) -and ($modus -ne 'fenster' -or -not (Frei))) "$((Stand $s).maus)"
    $r = [W+R]::new(); $null = [W]::GetWindowRect($s.hwnd, [ref]$r); Write-Host "  Fenster $($r.L),$($r.T) bis $($r.Re),$($r.U)"; $ziel = @(@(($vx + $vb - 5), ($vy + $vh - 5)), @(($vx + $vb - 5), ($vy + 5)), @(($vx + 5), ($vy + $vh - 5)), @(($vx + 5), ($vy + 5)))
    if ($modus -eq 'fenster') { $null = [W]::SetCursorPos($ziel[0][0], $ziel[0][1]); $p = [W+P]::new(); $null = [W]::GetCursorPos([ref]$p); Pruefe "$n`: Gegenprobe, solange gefangen kommt sie nicht hinaus" ($p.X -lt $r.Re -and $p.Y -lt $r.U) "$($p.X),$($p.Y)" }
    $null = [W]::Taste($W_, $true); $null = Warte { (Stand $s).gas -eq '1' } 1500; Pruefe "$n`: Gas kommt an" ((Stand $s).gas -eq '1')
    # Die Windows-Taste
    $weg = 'Windows-Taste'; $null = [W]::Taste($WIN, $true); $null = [W]::Taste($WIN, $false); $u = Warte { [W]::GetForegroundWindow() -ne $s.hwnd } 3000; $anderes = $null
    if ($u -lt 0) { Hinweis "${n}: Das Startmenue geht auf diesem Rechner nicht auf, ein anderes Programm nimmt den Fokus"; $weg = 'anderes Programm'; $anderes = Start-Process notepad -PassThru; $null = Warte { $anderes.Refresh(); $anderes.HasExited -or $anderes.MainWindowHandle -ne [IntPtr]::Zero } 8000; if (-not $anderes.HasExited) { $null = [W]::Vorn($anderes.MainWindowHandle) }; $u = Warte { [W]::GetForegroundWindow() -ne $s.hwnd } 3000 }
    $f = Warte { (Stand $s).maus -eq 'frei' } 3000; $null = [W]::Taste($W_, $false); Start-Sleep -Milliseconds 500; $t = Stand $s; Foto "$modus`_$lage`_weg"
    Pruefe "$n`: $weg nimmt dem Spiel den Fokus" ($u -ge 0) "vorn ist jetzt '$([W]::Klasse([W]::GetForegroundWindow()))'"; Pruefe "$n`: $weg laesst die Maus los" ($f -ge 0 -and $f -lt 300 -and (Frei)) "nach $f ms"; $werte.Add("| $n, $weg, Maus frei | $f ms | |")
    Pruefe "$n`: Gas ist losgelassen" ($t.gas -eq '0'); Pruefe "$n`: $(if ($lage -eq 'freunde') { 'keine Pause' } else { 'Pause geht auf' })" ($t.schirm -eq $(if ($lage -eq 'freunde') { 'keiner' } else { 'pause' })) $t.schirm; Pruefe "$n`: 30 Bilder im Hintergrund" ($t.bilder -eq '30') $t.bilder; Pruefe "$n`: Fenster bleibt stehen (nicht minimiert)" (-not [W]::IsIconic($s.hwnd))
    foreach ($z in $ziel) { $null = [W]::SetCursorPos($z[0], $z[1]); Start-Sleep -Milliseconds 400; $p = [W+P]::new(); $null = [W]::GetCursorPos([ref]$p); Pruefe "$n`: Maus auf $($z[0]),$($z[1]) und bleibt da" ([math]::Abs($p.X - $z[0]) -le 1 -and [math]::Abs($p.Y - $z[1]) -le 1) "$($p.X),$($p.Y)" }
    # und zurueck
    if ($anderes -and -not $anderes.HasExited) { $anderes.Kill() } elseif ($weg -eq 'Windows-Taste') { Tipp $ESC; Start-Sleep -Milliseconds 500 }
    $null = [W]::Vorn($s.hwnd); $null = Warte { (Stand $s).vorn -eq '1' }; Start-Sleep -Milliseconds 600; $t = Stand $s; Pruefe "$n`: zurueck im Spiel, die Maus wird nicht von selbst gefangen" ($t.vorn -eq '1' -and $t.maus -eq 'frei') "vorn $($t.vorn), Maus $($t.maus)"
    if ($lage -eq 'freunde') {
        $x = [int](($r.L + $r.Re) / 2); $y = [int](($r.T + $r.U) / 2); $h0 = [int](Stand $s).hupe; Klick $x $y; $null = Warte { (Stand $s).maus -eq 'gefangen' } 2000; $t = Stand $s; Pruefe "$n`: Klick ins Bild faengt sie wieder" ($t.maus -eq 'gefangen'); Pruefe "$n`: der Klick loest sonst nichts aus" ([int]$t.hupe -eq $h0) "hupe $h0, dann $($t.hupe)"
        Start-Sleep -Milliseconds 400; Klick $x $y; Start-Sleep -Milliseconds 300; Pruefe "$n`: Gegenprobe, der naechste Klick zaehlt" ([int](Stand $s).hupe -eq $h0 + 1) "hupe $((Stand $s).hupe)"
    } else { Tipp $ESC; $null = Warte { (Stand $s).maus -eq 'gefangen' } 2000; $t = Stand $s; Pruefe "$n`: Weiterfahren faengt sie wieder" ($t.maus -eq 'gefangen' -and $t.schirm -eq 'keiner') "Maus $($t.maus), $($t.schirm)" }
    # Alt+Tab
    $null = [W]::Taste($ALT, $true); Tipp $TAB; $null = [W]::Taste($ALT, $false); $u = Warte { [W]::GetForegroundWindow() -ne $s.hwnd } 2500; if ($u -ge 0) { $f = Warte { (Stand $s).maus -eq 'frei' } 2000; Pruefe "$n`: Alt+Tab laesst die Maus los" ($f -ge 0 -and (Frei)) "nach $f ms"; $null = [W]::Vorn($s.hwnd); Start-Sleep -Milliseconds 500 } else { Hinweis "${n}: Alt+Tab wechselt hier nicht (kein zweites Fenster offen)" }
    Endwerte "$n, $(if ($lage -eq 'freunde') { 'Alt+F4' } else { 'Fenster schliessen' })" (Schliesse $s $(if ($lage -eq 'freunde') { 'altf4' } else { 'x' }))
} }

Write-Host '== Router meldet sich nie'; $zahl++; $s = Starte 'router_stumm' "--modus=voll --freunde --router=stumm --zahl=$zahl"; if ($s.da) { $null = InFahrt $s; Endwerte 'Router meldet sich nie' (Schliesse $s 'x') } else { Pruefe 'Router-Probe startet' $false }

Write-Host '== Zweimal gestartet'; $a = Starte 'erstes' "--modus=fenster --einmal --zahl=$zahl"; if ($a.da) {
    $null = InFahrt $a; $np = Start-Process notepad -PassThru; $null = Warte { $np.Refresh(); $np.HasExited -or $np.MainWindowHandle -ne [IntPtr]::Zero } 8000; if (-not $np.HasExited) { $null = [W]::Vorn($np.MainWindowHandle) }; Start-Sleep -Milliseconds 500; $hinten = [W]::GetForegroundWindow() -ne $a.hwnd
    $b = Starte 'zweites' "--modus=fenster --einmal --zahl=99"; $null = Warte { $b.p.HasExited } 10000; Pruefe 'Das zweite Spiel geht von selbst wieder zu' ($b.p.HasExited -and -not $b.da); if (-not $b.p.HasExited) { $b.p.Kill() }
    $u = Warte { [W]::GetForegroundWindow() -eq $a.hwnd } 3000; if ($u -ge 0) { Pruefe 'Das erste kommt nach vorn' $hinten "war hinten: $hinten" } else { Hinweis 'Das erste Fenster blinkt nur in der Leiste (Windows hat das Nach-vorn-Holen hier nicht erlaubt)' }; Pruefe 'Das erste hat den Ruf gehoert' ([bool]((Zeilen $a.log) -match 'dieses Fenster kommt nach vorn'))
    if (-not $np.HasExited) { $np.Kill() }; Endwerte 'nach dem zweiten Start' (Schliesse $a 'x')
} else { Pruefe 'Erstes Spiel startet' $false }

Write-Host '== Zehnmal nacheinander'; $lang = 0; $heil = 0
foreach ($i in 1..10) { $zahl++; $s = Starte "oft_$i" "--modus=voll --zahl=$zahl"; if (-not $s.da) { if (-not $s.p.HasExited) { $s.p.Kill() }; continue }; if ((Zeilen $s.log) -contains "[P] geladen $($zahl - 1)") { $heil++ }; $e = Schliesse $s 'x'; if ($e.ende) { $lang = [math]::Max($lang, $e.prozess) } else { $lang = 99999 } }
$werte.Add("| zehnmal nacheinander, laengstes | | $lang ms |"); Pruefe 'Zehnmal beendet, jedes Mal unter 1,5 s' ($lang -gt 0 -and $lang -lt 1500) "$lang ms"; Pruefe 'Der Spielstand war jedes Mal richtig' ($heil -eq 10) "$heil von 10"

$t = @('# Fensterpruefung auf Windows', '', "$([Environment]::OSVersion.VersionString), Grafikweg ``$($script:Treiber)``, Bildschirm $($schirm.Width)x$($schirm.Height)", '', "$($gut.Count) gut, $($fehler.Count) Fehler, $($hinweise.Count) Hinweise", '', '| Was | Fenster weg / Maus frei | Prozess weg |', '|---|---|---|') + $werte + @('')
foreach ($f in $fehler) { $t += "- FEHLER: $f" }; foreach ($h in $hinweise) { $t += "- Hinweis: $h" }
$t | Set-Content "$Ergebnis\uebersicht.md" -Encoding utf8; if ($env:GITHUB_STEP_SUMMARY) { $t | Add-Content $env:GITHUB_STEP_SUMMARY -Encoding utf8 }; $t | Write-Host
exit [math]::Min($fehler.Count, 100)
