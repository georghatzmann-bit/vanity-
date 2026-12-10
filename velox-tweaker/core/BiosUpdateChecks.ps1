# VELOX - core/BiosUpdateChecks.ps1
# BIOS-Update, Teil 2: die Sicherheits-Pruefungen VOR "Jetzt aktualisieren". Rein (Get-VxBiosUpdateChecks) und
# gut testbar; die Umgebung (Netzteil, Akku, laufende Spiele, offene Neustarts) liest Get-VxBiosUpdateEnv.
#
# Pruefungen (jede mit Zustand ok | info | warn | fail; "fail" sperrt den Knopf, immer):
#   admin        VELOX braucht Administratorrechte
#   power        Laptop: am Netzteil; Desktop: Hinweis auf stabilen Strom
#   battery      Laptop: Akku ueber 50 %
#   games        kein Spiel laeuft
#   windows      kein offener Neustart von Windows Update, kein laufender Update-Dienst
#   bitlocker    an -> VELOX pausiert es fuer die naechsten Neustarts (offizieller Befehl Suspend-BitLocker)
#   rescue       Hinweis auf die Notfall-Wiederherstellung des Herstellers (nur Information)
# Nur Funktionsdefinitionen.

# ------------------------------------------------------------------ the environment

# @{ acPower; hasBattery; batteryPercent; games[]; pendingReboot[]; updateBusy[]; admin; bitlocker } - what is true NOW.
function Get-VxBiosUpdateEnv($Facts) {
    $ctx = $global:VxCtx
    $data = Get-VxBiosUpdateData
    $env0 = [ordered]@{ acPower = $true; hasBattery = $false; batteryPercent = $null; games = @(); pendingReboot = @(); updateBusy = @(); admin = [bool]$Facts.admin; bitlocker = [string]$Facts.bitlocker.state; laptop = ([string]$Facts.formFactor -eq 'laptop') }
    $sim = $null
    try { $sim = Get-VxBiosSimAuto } catch { $sim = $null }
    if ($null -ne $sim -and $sim.ContainsKey('update') -and $null -ne $sim.update -and $sim.update.ContainsKey('env')) {
        $e = $sim.update.env
        foreach ($k in @('acPower', 'hasBattery', 'batteryPercent')) { if ($e.ContainsKey($k)) { $env0[$k] = $e[$k] } }
        if (-not $e.ContainsKey('hasBattery')) { $env0.hasBattery = $env0.laptop }
        if (-not $e.ContainsKey('batteryPercent') -and $env0.hasBattery) { $env0.batteryPercent = 100 }
        $env0.games = @(@($e.games) | Where-Object { $_ } | ForEach-Object { [string]$_ })
        if ([bool](Get-VxProp $e 'pendingReboot' $false)) { $env0.pendingReboot = @('Windows Update') }
        if ([bool](Get-VxProp $e 'updateBusy' $false)) { $env0.updateBusy = @('TiWorker') }
        if ($e.ContainsKey('admin')) { $env0.admin = [bool]$e.admin }
        return $env0
    }
    if ($ctx.Simulate -or -not $ctx.Windows) { return $env0 }
    # --- real PC
    try {
        $bat = @(Get-VxCim 'Win32_Battery')
        if ($bat.Count -gt 0) {
            $env0.hasBattery = $true
            $st = [int]$bat[0].BatteryStatus
            $env0.acPower = (@(2, 3, 6, 7, 8, 9, 11) -contains $st)
            $env0.batteryPercent = [int]$bat[0].EstimatedChargeRemaining
        }
    } catch { $env0.acPower = $null }
    $procs = @()
    try { $procs = @(Get-Process -ErrorAction Stop | ForEach-Object { $_.ProcessName.ToLowerInvariant() } | Select-Object -Unique) } catch { $procs = @() }
    $gameNames = New-Object System.Collections.Generic.List[string]
    foreach ($g in @($data.processes.gameExtra)) { if ($procs -contains [string]$g) { $gameNames.Add([string]$g) } }
    try {
        foreach ($t in @(Get-VxBiosGameTexts)) {
            $leaf = ([string]$t).Split(' ')[-1] -replace '\.exe$', ''
            if ($leaf.Length -ge 3 -and $procs -contains $leaf -and -not $gameNames.Contains($leaf)) { $gameNames.Add($leaf) }
        }
    } catch { $null = $_ }
    $env0.games = $gameNames.ToArray()
    $pend = @()
    try {
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $pend += 'Windows-Komponenten' }
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pend += 'Windows Update' }
        $pf = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue).PendingFileRenameOperations
        if (@(@($pf) | Where-Object { $_ }).Count -gt 0) { $pend += 'Dateien, die erst nach einem Neustart ersetzt werden' }
    } catch { $null = $_ }
    $env0.pendingReboot = $pend
    # "Windows installiert gerade Updates" only when Windows Update really installs right now (its own
    # installer says IsBusy) or a stand-alone update (wusa) runs. TiWorker / TrustedInstaller are NOT a sign:
    # they also run for hours of routine maintenance on a fully updated PC (the 4.1.0 false alarm).
    $busy = @($data.processes.updateBusy | Where-Object { $procs -contains [string]$_ })
    try {
        $inst = New-Object -ComObject 'Microsoft.Update.Installer' -ErrorAction Stop
        if ([bool]$inst.IsBusy) { $busy += 'Windows Update' }
    } catch { $null = $_ }
    $env0.updateBusy = @($busy)
    return $env0
}

# ------------------------------------------------------------------ the checks (pure)

function New-VxBiosCheck([string]$Id, [string]$Label, [string]$State, [string]$Detail, [string]$Fix = '') {
    return [ordered]@{ id = $Id; label = $Label; state = $State; blocking = ($State -eq 'fail'); detail = $Detail; fix = $Fix }
}

# $Env: Get-VxBiosUpdateEnv, $Vendor: the update-sources entry of this PC's vendor. Returns the checks in display order.
# -FlashInBios: the flash itself happens later in the BIOS (USB stick / vendor tool on ASUS, MSI, Gigabyte,
# ASRock). Then an open Windows update does not block preparing the stick - it only gets a hint.
function Get-VxBiosUpdateChecks($Env, $Vendor, $Data, [switch]$FlashInBios) {
    $min = [int]$Data.checks.minBatteryPercent
    $c = New-Object System.Collections.ArrayList
    # --- admin
    if ($Env.admin) { [void]$c.Add((New-VxBiosCheck 'admin' 'Administratorrechte' 'ok' 'VELOX läuft mit den nötigen Rechten.')) }
    else { [void]$c.Add((New-VxBiosCheck 'admin' 'Administratorrechte' 'fail' 'Ein BIOS-Update braucht Administratorrechte.' 'Starte VELOX über „Start.bat“ neu und bestätige die Windows-Rückfrage.')) }
    # --- power
    if ($Env.laptop -or $Env.hasBattery) {
        if ($Env.acPower -eq $true) { [void]$c.Add((New-VxBiosCheck 'power' 'Netzteil' 'ok' 'Der Laptop hängt am Netzteil.')) }
        elseif ($Env.acPower -eq $false) { [void]$c.Add((New-VxBiosCheck 'power' 'Netzteil' 'fail' 'Der Laptop läuft gerade auf Akku. Für ein BIOS-Update muss das Netzteil stecken.' 'Netzteil anstecken und prüfen, ob das Ladesymbol erscheint.')) }
        else { [void]$c.Add((New-VxBiosCheck 'power' 'Netzteil' 'fail' 'VELOX konnte nicht erkennen, ob das Netzteil steckt.' 'Netzteil anstecken und noch einmal prüfen.')) }
        if ($null -eq $Env.batteryPercent) { [void]$c.Add((New-VxBiosCheck 'battery' 'Akku-Ladung' 'fail' 'Der Akkustand ließ sich nicht lesen.' 'Netzteil anstecken und noch einmal prüfen.')) }
        elseif ([int]$Env.batteryPercent -gt $min) { [void]$c.Add((New-VxBiosCheck 'battery' 'Akku-Ladung' 'ok' ('Akku bei {0} % – genug (mehr als {1} %).' -f [int]$Env.batteryPercent, $min))) }
        else { [void]$c.Add((New-VxBiosCheck 'battery' 'Akku-Ladung' 'fail' ('Akku nur bei {0} %. Für ein BIOS-Update müssen es mehr als {1} % sein.' -f [int]$Env.batteryPercent, $min) 'Erst aufladen, dann noch einmal prüfen.')) }
    } else {
        [void]$c.Add((New-VxBiosCheck 'power' 'Stromversorgung' 'info' 'Desktop-PC: sorge dafür, dass der Strom stabil bleibt (keine Mehrfachsteckdose mit Schalter, kein Gewitter). Eine USV ist ideal.'))
    }
    # --- games
    if (@($Env.games).Count -eq 0) { [void]$c.Add((New-VxBiosCheck 'games' 'Kein Spiel läuft' 'ok' 'Es läuft kein Spiel.')) }
    else { [void]$c.Add((New-VxBiosCheck 'games' 'Kein Spiel läuft' 'fail' ('Gerade läuft: ' + (Join-VxGermanList @($Env.games)) + '.') 'Beende das Spiel ganz (auch den Launcher), dann noch einmal prüfen.')) }
    # --- windows update
    if ($FlashInBios -and (@($Env.pendingReboot).Count -gt 0 -or @($Env.updateBusy).Count -gt 0)) {
        $why = if (@($Env.updateBusy).Count -gt 0) { 'Windows installiert gerade ein Update.' } else { 'Windows wartet noch auf einen Neustart (' + (Join-VxGermanList @($Env.pendingReboot)) + ').' }
        [void]$c.Add((New-VxBiosCheck 'windows' 'Windows ist fertig' 'info' ($why + ' Für den Stick ist das kein Problem – geflasht wird erst im BIOS nach dem Neustart.') 'Starte erst neu, wenn Windows fertig ist (Windows-Update-Symbol unten rechts).'))
    }
    elseif (@($Env.pendingReboot).Count -gt 0) { [void]$c.Add((New-VxBiosCheck 'windows' 'Windows ist fertig' 'fail' ('Windows wartet noch auf einen Neustart (' + (Join-VxGermanList @($Env.pendingReboot)) + '). Ein BIOS-Update dazwischen kann Probleme machen.') 'Starte den PC einmal neu, dann noch einmal prüfen.')) }
    elseif (@($Env.updateBusy).Count -gt 0) { [void]$c.Add((New-VxBiosCheck 'windows' 'Windows ist fertig' 'fail' 'Windows installiert gerade Updates.' 'Warte, bis Windows fertig ist, dann noch einmal prüfen.')) }
    else { [void]$c.Add((New-VxBiosCheck 'windows' 'Windows ist fertig' 'ok' 'Kein Update wartet auf einen Neustart.')) }
    # --- bitlocker
    $n = [int]$Data.checks.bitlockerSuspendReboots
    switch ([string]$Env.bitlocker) {
        'on' { [void]$c.Add((New-VxBiosCheck 'bitlocker' 'BitLocker' 'info' ('BitLocker ist an. VELOX pausiert es vor dem Update für die nächsten {0} Neustarts (offizieller Windows-Befehl Suspend-BitLocker), damit Windows nach dem BIOS-Update nicht nach dem Wiederherstellungsschlüssel fragt. Danach schaltet es sich von selbst wieder ein. Halte den Schlüssel trotzdem bereit (aka.ms/myrecoverykey).' -f $n))) }
        'suspended' { [void]$c.Add((New-VxBiosCheck 'bitlocker' 'BitLocker' 'info' 'BitLocker ist gerade pausiert – das ist für das Update in Ordnung. Es schaltet sich nach ein paar Neustarts selbst wieder ein.')) }
        'off' { [void]$c.Add((New-VxBiosCheck 'bitlocker' 'BitLocker' 'ok' 'BitLocker ist aus – nichts zu beachten.')) }
        default { [void]$c.Add((New-VxBiosCheck 'bitlocker' 'BitLocker' 'warn' 'VELOX konnte BitLocker nicht lesen. Wenn dein Laufwerk verschlüsselt ist, halte den Wiederherstellungsschlüssel bereit (aka.ms/myrecoverykey).')) }
    }
    # --- rescue (information, always shown)
    $rescue = Get-VxProp $Vendor 'rescue'
    if ($null -ne $rescue) { [void]$c.Add((New-VxBiosCheck 'rescue' 'Notfall-Wiederherstellung' 'info' ([string]$rescue.text) ([string](Get-VxProp $rescue 'url' '')))) }
    return $c.ToArray()
}

# canStart = no check failed.
function Test-VxBiosChecksPass($Checks) {
    return (@(@($Checks) | Where-Object { $_.state -eq 'fail' }).Count -eq 0)
}

# One short token that ties the user's "Ja, aktualisieren" to exactly this version, source and method.
function New-VxBiosUpdateToken($Identity, $Offer, [string]$Method) {
    $t = ((@([string]$Identity.vendor, [string]$Identity.model, [string]$Identity.biosVersion, [string]$Offer.latest.version, [string]$Offer.latest.url, [string]$Offer.latest.hash, $Method)) -join '|')
    return (Get-VxShortHash $t)
}

# BitLocker: pause for $Count restarts. The official cmdlet when it exists, else the same thing through WMI.
function Suspend-VxBitLockerFor([int]$Count) {
    $drive = [string]$env:SystemDrive
    if (-not $drive) { $drive = 'C:' }
    if (Get-Command -Name 'Suspend-BitLocker' -ErrorAction SilentlyContinue) {
        $null = Suspend-BitLocker -MountPoint $drive -RebootCount $Count -ErrorAction Stop
        return $true
    }
    $vol = @(Get-CimInstance -Namespace 'root/cimv2/Security/MicrosoftVolumeEncryption' -ClassName 'Win32_EncryptableVolume' -Filter ("DriveLetter='{0}'" -f $drive) -OperationTimeoutSec 15 -ErrorAction Stop)
    if ($vol.Count -eq 0) { return $false }
    $r = Invoke-CimMethod -InputObject $vol[0] -MethodName 'DisableKeyProtectors' -Arguments @{ DisableCount = [uint32]$Count } -ErrorAction Stop
    return ([int]$r.ReturnValue -eq 0)
}
