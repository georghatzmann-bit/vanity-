@echo off
rem ZWEITAKT Online-Hilfe: oeffnet die Windows-Firewall fuer das Spiel und prueft, warum man online nicht zusammenkommt.
rem Einfach doppelklicken. Der eigentliche Teil steht unten als PowerShell-Text in derselben Datei.
setlocal DisableDelayedExpansion
chcp 65001 >nul
title ZWEITAKT Online-Hilfe
set "ZT_DATEI=%~f0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$t = [IO.File]::ReadAllText($env:ZT_DATEI, [Text.Encoding]::UTF8); & ([ScriptBlock]::Create($t.Substring($t.LastIndexOf('#=PS=#'))))"
set "ZT_ENDE=%ERRORLEVEL%"
if not defined ZT_TEST pause
exit /b %ZT_ENDE%
#=PS=#
$ErrorActionPreference = 'Continue'; $ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$test = [bool]$env:ZT_TEST; $exeName = 'ZweitaktHeimsheim.exe'
$bericht = New-Object Collections.Generic.List[string]; $tun = New-Object Collections.Generic.List[string]
function Kopf($t) { Write-Host ''; Write-Host "=== $t ===" -ForegroundColor Cyan }
function Gut($t) { Write-Host "  OK    $t" -ForegroundColor Green; $bericht.Add("OK    $t") }
function Hinweis($t) { Write-Host "  ACHTUNG  $t" -ForegroundColor Yellow; $bericht.Add("ACHT  $t") }
function Schlecht($t) { Write-Host "  PROBLEM  $t" -ForegroundColor Red; $bericht.Add("PROBL $t") }

Write-Host ''
Write-Host '  ZWEITAKT Online-Hilfe' -ForegroundColor White
Write-Host '  Das macht dieses Programm:'
Write-Host '    1. Es erlaubt dem Spiel den Weg durch die Windows-Firewall (nur dem Spiel, sonst nichts).'
Write-Host '    2. Es prüft dein Internet und sagt dir, woran es hängt.'
Write-Host '  An deinem Router ändert es nichts.'
if (-not $test) { Write-Host ''; [void](Read-Host '  Drück Enter zum Starten, oder mach das Fenster zu') }

# ------------------------------------------------------------ 1. Spiel finden
Kopf '1/4 Spiel suchen'
$orte = @(); $version = ''
try {
    $k = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ZweitaktHeimsheim' -ErrorAction Stop
    $version = [string]$k.DisplayVersion; if ($k.InstallLocation) { $orte += [string]$k.InstallLocation }
} catch { }
$orte += (Join-Path $env:LOCALAPPDATA 'Programs\ZweitaktHeimsheim')
$exe = ''
foreach ($o in $orte) { if (-not $exe) { $p = Join-Path $o $exeName; if (Test-Path -LiteralPath $p) { $exe = (Get-Item -LiteralPath $p).FullName } } }
if (-not $exe) { $l = Get-Process -Name 'ZweitaktHeimsheim' -ErrorAction SilentlyContinue | Select-Object -First 1; if ($l -and $l.Path) { $exe = $l.Path } }
if ($exe) { Gut ("Spiel gefunden" + $(if ($version) { ", Version $version" })) }
else { Schlecht 'Das Spiel ist auf diesem PC nicht installiert.'; $tun.Add('Installiere ZWEITAKT mit dem Launcher und starte diese Datei danach noch einmal.') }

# ------------------------------------------------------------ 2. Firewall
Kopf '2/4 Windows-Firewall'
$fw = @'
param([string]$Exe, [string]$Ergebnis)
$ErrorActionPreference = 'Stop'
try {
    $weg = 0
    foreach ($f in @(Get-NetFirewallApplicationFilter)) {
        if ([Environment]::ExpandEnvironmentVariables([string]$f.Program) -ine $Exe) { continue }
        foreach ($r in @($f | Get-NetFirewallRule)) {
            if ($r.DisplayName -eq 'ZWEITAKT Online') { $r | Remove-NetFirewallRule }
            elseif ([string]$r.Action -eq 'Block') { $r | Remove-NetFirewallRule; $weg++ }
        }
    }
    [void](New-NetFirewallRule -DisplayName 'ZWEITAKT Online' -Description 'Mit Freunden fahren (ZWEITAKT: HEIMSHEIM)' -Direction Inbound -Action Allow -Protocol UDP -Program $Exe -Profile Any)
    [IO.File]::WriteAllText($Ergebnis, "gut $weg")
} catch { [IO.File]::WriteAllText($Ergebnis, 'nein ' + $_.Exception.Message) }
'@
if ($exe) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('zweitakt_' + [Guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory -Path $tmp)
    $erg = Join-Path $tmp 'ergebnis.txt'; $satz = ''
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -and $env:ZT_TEST -ne '2'
    try {
        if ($admin) { & ([ScriptBlock]::Create($fw)) -Exe $exe -Ergebnis $erg }
        else {
            Write-Host '  Gleich fragt Windows, ob du das erlaubst. Klick auf Ja.'
            $ps1 = Join-Path $tmp 'firewall.ps1'; [IO.File]::WriteAllText($ps1, $fw, (New-Object Text.UTF8Encoding($true)))
            Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ps1`" -Exe `"$exe`" -Ergebnis `"$erg`""
        }
        if (Test-Path -LiteralPath $erg) { $satz = [IO.File]::ReadAllText($erg) }
    } catch { $satz = 'abgelehnt' }
    if ($satz -like 'gut*') {
        if ([int]($satz -replace '\D', '') -gt 0) { Gut 'Das Spiel war in der Firewall gesperrt. Jetzt ist es frei.' } else { Gut 'Das Spiel darf durch die Windows-Firewall.' }
    } elseif ($satz -like 'nein*') { Hinweis ('Die Firewall ließ sich nicht ändern: ' + $satz.Substring(5)) }
    else { Hinweis 'Die Firewall wurde nicht geändert, weil die Erlaubnis fehlt.'; $tun.Add('Starte diese Datei noch einmal und klick auf Ja, wenn Windows fragt. Du brauchst dafür das Passwort vom Admin des PCs, falls du nicht selbst Admin bist.') }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
$fremd = @(); foreach ($art in 'FirewallProduct', 'AntiVirusProduct') { try { $fremd += Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName $art -ErrorAction Stop | ForEach-Object { $_.displayName } } catch { } }
$fremd = @($fremd | Where-Object { $_ -and $_ -notmatch 'Defender' } | Sort-Object -Unique)
if ($fremd.Count) { Hinweis ('Eigener Virenschutz läuft: ' + ($fremd -join ', ') + '. Er kann das Spiel zusätzlich sperren.') }

# ------------------------------------------------------------ 3. Internet
Kopf '3/4 Internet'
function Seite($url) {
    try { $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10; return $r }
    catch { return $null }
}
$mani = Seite 'https://github.com/georghatzmann-bit/vanity-/releases/download/zweitakt/manifest.json'; $neu = ''
if ($mani) { try { $c = $mani.Content; if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }; $neu = [string](($c.TrimStart([char]0xFEFF) | ConvertFrom-Json).version) } catch { } }
$n1 = [bool](Seite 'https://ntfy.sh/v1/health'); $n2 = [bool](Seite 'https://0.peerjs.com/')
$netz = $mani -or $n1 -or $n2
if (-not $netz) { Schlecht 'Dieser PC kommt gerade nicht ins Internet.'; $tun.Add('Prüf dein WLAN oder Kabel. Danach diese Datei noch einmal starten.') }
else {
    Gut 'Internet ist da.'
    if ($exe -and $version -and $neu) {
        if ($version -eq $neu) { Gut "Das Spiel ist aktuell ($neu)." }
        else { Schlecht "Dein Spiel ist nicht aktuell: Du hast $version, neu ist $neu."; $tun.Add("Öffne den Launcher und hol das Update auf $neu. Alle in der Runde brauchen dieselbe Version.") }
    }
    if ($n1 -and $n2) { Gut 'Der Code-Dienst ist erreichbar (beide Wege).' }
    elseif ($n1 -or $n2) { Gut 'Der Code-Dienst ist erreichbar (ein Weg von zwei, das reicht).' }
    else {
        Schlecht 'Dein Internet sperrt die zwei Seiten, über die ihr euch mit dem Code findet.'
        $tun.Add('Meistens ist das eine Kindersicherung oder ein Werbeblocker im Router. Wem der Router gehört, der muss diese zwei Seiten erlauben: ntfy.sh und 0.peerjs.com. Schneller Test: Geh kurz mit dem Hotspot vom Handy ins Internet.')
    }
}

# ------------------------------------------------------------ 4. Router
Kopf '4/4 Router'
function Lausch([Net.Sockets.AddressFamily]$fam) {
    $da = @{}; $u = $null
    try {
        $u = New-Object Net.Sockets.UdpClient(0, $fam); $ziele = @()
        foreach ($s in 'stun.cloudflare.com:3478', 'stun.l.google.com:19302', 'stun.nextcloud.com:3478', 'stun.sipgate.net:3478') {
            $h, $p = $s.Split(':')
            try { $ip = [Net.Dns]::GetHostAddresses($h) | Where-Object { $_.AddressFamily -eq $fam } | Select-Object -First 1; if ($ip) { $ziele += , @($h, (New-Object Net.IPEndPoint($ip, [int]$p))) } } catch { }
        }
        foreach ($runde in 1..3) {
            foreach ($z in $ziele) {
                if ($da.ContainsKey([string]$z[1])) { continue }
                $b = New-Object byte[] 20; (New-Object Random).NextBytes($b); $b[0] = 0; $b[1] = 1; $b[2] = 0; $b[3] = 0; $b[4] = 0x21; $b[5] = 0x12; $b[6] = 0xA4; $b[7] = 0x42
                try { [void]$u.Send($b, 20, $z[1]) } catch { }
            }
            $bis = [DateTime]::UtcNow.AddMilliseconds(1300)
            while ([DateTime]::UtcNow -lt $bis -and $da.Count -lt $ziele.Count) {
                if ($u.Available -le 0) { Start-Sleep -Milliseconds 15; continue }
                $von = New-Object Net.IPEndPoint($(if ($fam -eq 'InterNetworkV6') { [Net.IPAddress]::IPv6Any } else { [Net.IPAddress]::Any }), 0)
                try { $a = $u.Receive([ref]$von) } catch { continue }
                if ($a.Length -lt 28 -or $a[0] -ne 1 -or $a[1] -ne 1) { continue }
                $i = 20
                while ($i + 8 -le $a.Length) {
                    $typ = [int]$a[$i] * 256 + $a[$i + 1]; $lang = [int]$a[$i + 2] * 256 + $a[$i + 3]
                    if ($typ -eq 0x20 -or $typ -eq 1) { $port = [int]$a[$i + 6] * 256 + $a[$i + 7]; if ($typ -eq 0x20) { $port = $port -bxor 0x2112 }; $da[[string]$von] = $port; if ($typ -eq 0x20) { break } }
                    $i += 4 + $lang + ((4 - $lang % 4) % 4)
                }
            }
        }
    } catch { } finally { if ($u) { $u.Close() } }
    return $da
}
$vpn = @([Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object { [string]$_.OperationalStatus -eq 'Up' -and ($_.Name + ' ' + $_.Description) -match 'WireGuard|NordLynx|NordVPN|OpenVPN|TAP-Windows|Wintun|Proton|Mullvad|Surfshark|CyberGhost|ExpressVPN|WARP|OpenConnect|AnyConnect|FortiClient' } | ForEach-Object { $_.Name })
if ($netz) {
    $v4 = Lausch ([Net.Sockets.AddressFamily]::InterNetwork); $v6 = Lausch ([Net.Sockets.AddressFamily]::InterNetworkV6)
    if ($v6.Count) { Gut 'Neues Internet (IPv6) geht. Hat dein Freund das auch, klappt es fast immer direkt.' } else { $bericht.Add('INFO  Kein IPv6') }
    $ports = @($v4.Values | Sort-Object -Unique)
    if ($v4.Count -eq 0 -and $v6.Count -eq 0) {
        Schlecht 'Dein Netz sperrt die Verbindung, die Spiele brauchen (UDP).'
        $tun.Add('Das macht der Router, das WLAN (zum Beispiel Schule, Firma, Gäste-WLAN) oder ein Virenschutz. Mit dem Hotspot vom Handy klappt es meistens. Auf Dauer muss es der Besitzer vom Router dort freigeben.')
    } elseif ($v4.Count -ge 2 -and $ports.Count -gt 1) {
        Hinweis "Dein Router ist streng ($($v4.Count) Antworten, $($ports.Count) Nummern)."
        $tun.Add('Das Spiel probiert von selbst, daran vorbeizukommen. Klappt es nicht: Mach DU die Runde auf und lass deinen Freund beitreten. Oder lass zuerst einen dritten Freund in die Runde, dann leitet das Spiel über ihn weiter. Oder nimm den Hotspot vom Handy.')
    } elseif ($v4.Count -ge 2) { Gut 'Dein Router lässt das Spiel durch.' }
    else { Hinweis "Der Router ließ sich nur halb prüfen ($($v4.Count) Antworten)." }
}
if ($vpn.Count) { Hinweis 'Ein VPN ist an. Damit klappt es oft nicht.'; $tun.Add('Mach dein VPN aus, solange ihr zusammen spielt.') }

# ------------------------------------------------------------ Ergebnis
Write-Host ''; Write-Host '=== Ergebnis ===' -ForegroundColor White
if ($tun.Count -eq 0) {
    $s = 'Bei dir ist alles frei. Probier es jetzt noch einmal mit dem kurzen Code. Klappt es immer noch nicht, liegt es wahrscheinlich an der anderen Seite: Dann soll der Freund, der die Runde aufmacht, diese Datei auch starten.'
    Write-Host "  $s" -ForegroundColor Green; $bericht.Add("ERGEBNIS alles frei")
} else {
    Write-Host '  Das musst du jetzt machen:' -ForegroundColor Yellow
    $i = 0; foreach ($s in $tun) { $i++; Write-Host "  $i. $s"; $bericht.Add("TUN $i $s") }
}
$win = ''; try { $win = [string][Environment]::OSVersion.Version } catch { }
$text = "ZWEITAKT Online-Hilfe 1, Windows $win, " + (Get-Date -Format 'dd.MM.yyyy HH:mm') + "`r`n" + ($bericht -join "`r`n")
Write-Host ''
try { Set-Clipboard -Value $text -ErrorAction Stop; Write-Host '  Der Bericht ist kopiert. Schick ihn deinem Freund mit Strg+V.' -ForegroundColor Cyan; Write-Host '  Es stehen keine Adressen und keine Namen darin.' }
catch { Write-Host '  Mach bitte ein Foto von diesem Fenster und schick es deinem Freund.' -ForegroundColor Cyan }
Write-Host ''
exit 0
