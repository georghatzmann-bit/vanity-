# VELOX - core/BiosUpdate.ps1
# BIOS-Update, Teil 3: erkennen, anbieten, (nur nach ausdruecklicher Bestaetigung) starten, nachpruefen.
#
#   bios-update-check  { }                      liest Board/Hersteller/Version, fragt die OFFIZIELLE Quelle, prueft die
#                                                Sicherheits-Bedingungen und liefert alles fuer die Seite (nichts wird geaendert)
#   bios-update-apply  { confirm, acknowledged, token, password? }
#                                                startet das Update NUR ueber den Mechanismus des Herstellers und nur, wenn
#                                                alle Pruefungen jetzt bestanden sind
#   (Nachpruefung nach dem Neustart: bios-recheck in BiosVendorLedger.ps1 -> Get-VxBiosUpdateVerification)
#
# Wege (method.kind), in dieser Reihenfolge:
#   windows-update   Firmware-/UEFI-Kapsel ueber Windows Update (offiziell, von Windows und BIOS signaturgeprueft)
#   dell-dup         offizielles Dell-Update-Paket aus dem Dell-Katalog (MD5 + Dell-Signatur geprueft), "/s" ohne Neustart
#   lenovo-package   offizielles Lenovo-Paket aus dem Lenovo-Katalog (XML-Pruefsumme + SHA-256 + Lenovo-Signatur), nur winuptp.exe
#   hp-hpia          HP Image Assistant (offizielles HP-Programm), nur wenn installiert
#   guided           alles andere (ASUS/MSI/Gigabyte/ASRock-Mainboards, fehlende Werkzeuge): kuerzester sicherer Weg als Anleitung,
#                    VELOX startet nichts
# Nie still, nie ohne Bestaetigung, nie bei fehlgeschlagener Pruefung. VELOX flasht nie selbst.
# Nur Funktionsdefinitionen.

# ------------------------------------------------------------------ identity

function Get-VxBiosUpdateIdentity($Raw, $Facts) {
    $ctx = $global:VxCtx
    $data = Get-VxBiosUpdateData
    $vendor = Get-VxBiosOemVendor $Raw
    $vd = Get-VxProp $data.vendors $vendor
    if ($null -eq $vd) { $vd = $data.vendors.generic }
    $cs = Get-VxProp $Raw 'computerSystem'
    $bb = Get-VxProp $Raw 'baseBoard'
    $csModel = ([string](Get-VxProp $cs 'Model' '')).Trim()
    $model = [string]$Facts.board.model
    if (@('dell', 'hp', 'lenovo') -contains $vendor -and $csModel -and $csModel -notmatch '(?i)default string|to be filled|system product name') { $model = $csModel }
    $sku = ([string](Get-VxProp $cs 'SystemSKUNumber' '')).Trim()
    $prod = ([string](Get-VxProp $bb 'Product' '')).Trim().ToUpperInvariant()
    $dellId = ''; if ($sku -match '^[0-9A-Fa-f]{4}$') { $dellId = $sku.ToUpperInvariant() }
    $hpId = ''; if ($prod -match '^[0-9A-F]{4}$') { $hpId = $prod }
    $mtm = ''; if ($csModel -match '^([0-9A-Za-z]{4})') { $mtm = $Matches[1].ToUpperInvariant() }
    $os = '11'
    try { if ($null -ne $ctx.State.profile -and (Test-VxProp $ctx.State.profile.os 'isWin11') -and -not [bool]$ctx.State.profile.os.isWin11) { $os = '10' } } catch { $null = $_ }
    $o = [ordered]@{
        vendor = $vendor; vendorName = [string]$vd.name; model = $model; boardVendor = [string]$Facts.board.vendorName
        biosVersion = [string]$Facts.bios.version; biosDate = [string]$Facts.bios.date; biosMaker = [string]$Facts.bios.vendor
        formFactor = [string]$Facts.formFactor; dellSystemId = $dellId; hpPlatform = $hpId; lenovoMtm = $mtm; lenovoOs = $os
        key = ''; slug = ''; msCode = ''; platform = ''
    }
    # ASUS / MSI / Gigabyte / ASRock mainboards: the exact board name (core/BiosBoard.ps1)
    if (Test-VxBoardVendor $vendor) {
        $b = Get-VxBoardIdentity $Raw $Facts
        $o.model = [string]$b.model; $o.key = [string]$b.key; $o.slug = [string]$b.slug; $o.msCode = [string]$b.msCode; $o.platform = [string]$b.platform
    }
    return $o
}

# ------------------------------------------------------------------ Windows Update firmware (capsule)

function Get-VxWuFirmwareScript {
    return @'
$s = New-Object -ComObject Microsoft.Update.Session
$r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver'")
$o = @()
foreach ($u in $r.Updates) {
    if ([string]$u.DriverClass -eq 'Firmware') { $o += @{ title = [string]$u.Title; model = [string]$u.DriverModel; maker = [string]$u.DriverManufacturer; date = $(try { ([datetime]$u.DriverVerDate).ToString('yyyy-MM-dd') } catch { '' }) } }
}
Write-Output ('VXRESULT ' + (ConvertTo-Json -InputObject @{ updates = $o } -Compress -Depth 4))
'@
}

# @{ device = @{ name; version } | $null; windowsUpdate = @{ title; version; date } | $null; checked }
function Get-VxFirmwareCapsuleInfo([bool]$SearchUpdates) {
    $ctx = $global:VxCtx
    $o = [ordered]@{ device = $null; windowsUpdate = $null; searched = $false; error = '' }
    $sim = Get-VxBiosSimAuto
    if ($null -ne $sim -and $sim.ContainsKey('update') -and $null -ne $sim.update -and $sim.update.ContainsKey('capsule')) {
        $c = $sim.update.capsule
        if ($null -ne $c.device) { $o.device = [ordered]@{ name = [string]$c.device.name; version = [string]$c.device.version } }
        $o.searched = $SearchUpdates
        if ($SearchUpdates -and $null -ne $c.windowsUpdate) {
            $w = $c.windowsUpdate
            $o.windowsUpdate = [ordered]@{ title = [string]$w.title; version = [string]$w.version; date = [string]$w.date }
        }
        return $o
    }
    if ($ctx.Simulate -or -not $ctx.Windows) { return $o }
    try {
        foreach ($d in @(Get-VxCim 'Win32_PnPSignedDriver' 'root/cimv2' "DeviceClass='FIRMWARE'")) {
            if ([string]$d.DeviceName -match '(?i)system firmware|uefi|bios') { $o.device = [ordered]@{ name = [string]$d.DeviceName; version = [string]$d.DriverVersion }; break }
        }
    } catch { $null = $_ }
    if ($SearchUpdates -and $null -ne $o.device) {
        $o.searched = $true
        $r = Invoke-VxIsolated -Script (Get-VxWuFirmwareScript) -TimeoutSec 120 -Step 'Frage Windows Update nach Firmware-Updates'
        $res = Get-VxIsolatedResult ([string]$r.output)
        if ($null -eq $res) { $o.error = 'Windows Update hat nicht geantwortet.' }
        else {
            $rx = [string](Get-VxBiosUpdateData).windowsUpdate.titleMatch
            foreach ($u in @($res.updates)) {
                if ([string]$u.title -match $rx) {
                    $ver = ''; if ([string]$u.title -match '(\d+(?:\.\d+){1,3})') { $ver = $Matches[1] }
                    $o.windowsUpdate = [ordered]@{ title = [string]$u.title; version = $ver; date = [string]$u.date }
                    break
                }
            }
        }
    }
    return $o
}

# ------------------------------------------------------------------ which way

# @{ kind; name; automated; available; reason; toolPath; installUrl; text }
function Get-VxBiosUpdateMethod($Identity, $Offer, $Capsule, $Vendor, $Data) {
    $m = [ordered]@{ kind = 'guided'; name = [string](Get-VxProp $Vendor 'toolName' 'Anleitung'); automated = $false; available = $true; reason = ''; toolPath = ''; installUrl = ''; text = '' }
    if ($null -ne $Capsule.windowsUpdate) {
        $m.kind = 'windows-update'; $m.name = [string]$Data.windowsUpdate.name; $m.automated = $true; $m.text = [string]$Data.windowsUpdate.text
        return $m
    }
    if (-not $Offer.found) {
        $m.text = [string](Get-VxProp $Vendor 'text' '')
        $m.reason = [string]$Offer.reason
        return $m
    }
    $sim = Get-VxBiosSimAuto
    $tool = $null
    if ($null -ne $sim -and $sim.ContainsKey('update') -and $null -ne $sim.update -and $sim.update.ContainsKey('tool')) { $tool = $sim.update.tool }
    switch ([string]$Identity.vendor) {
        'dell' {
            $m.kind = 'dell-dup'; $m.name = [string]$Vendor.toolName; $m.automated = $true
            $m.text = 'VELOX lädt das offizielle Update-Paket von downloads.dell.com, prüft Prüfsumme und Dell-Signatur und startet es mit dem Schalter /s. Der PC wird nicht von allein neu gestartet – das BIOS wird beim nächsten Neustart eingespielt.'
        }
        'lenovo' {
            $pkg = Get-VxProp $Offer.extra 'package'
            $cmd = [string](Get-VxProp $Offer.latest 'installCmd' '')
            $allowed = @($Vendor.allowedInstallers | ForEach-Object { [string]$_ })
            $ok = $false
            foreach ($a in $allowed) { if ($cmd -match ('(?i)^%PACKAGEPATH%\\' + [regex]::Escape($a) + '(\s+-[a-z])*$')) { $ok = $true } }
            $m.kind = 'lenovo-package'; $m.name = [string]$Vendor.toolName
            if ($ok) {
                $m.automated = $true
                $m.text = 'VELOX lädt das offizielle Lenovo-Paket, prüft Katalog-Prüfsumme, SHA-256 und Lenovo-Signatur und startet es mit dem Befehl, den Lenovo selbst im Paket angibt.'
            } else {
                $m.kind = 'guided'; $m.automated = $false; $m.available = $true
                $m.reason = 'Der Installationsbefehl im Lenovo-Paket ist nicht einer, den VELOX kennt – deshalb startet VELOX ihn nicht.'
            }
        }
        'hp' {
            $m.kind = 'hp-hpia'; $m.name = [string]$Vendor.toolName
            $path = ''
            if ($null -ne $tool) { if ([bool]$tool.installed) { $path = 'HPImageAssistant.exe' } }
            else { foreach ($p in @($Vendor.toolPaths)) { $x = [Environment]::ExpandEnvironmentVariables([string]$p); try { if ([IO.File]::Exists($x)) { $path = $x; break } } catch { $null = $_ } } }
            if ($path) {
                $m.automated = $true; $m.toolPath = $path
                $m.text = 'VELOX startet das offizielle HP-Programm „HP Image Assistant“ nur für BIOS-Updates; HP lädt und prüft das Paket selbst.'
            } else {
                $m.kind = 'guided'; $m.automated = $false; $m.installUrl = [string]$Vendor.toolUrl
                $m.reason = 'Für HP gibt es das offizielle Programm „HP Image Assistant“. Es ist nicht installiert – VELOX lädt so etwas nicht selbst herunter.'
            }
        }
        { @('asus', 'msi', 'gigabyte', 'asrock') -contains $_ } {
            # VELOX prepares, the vendor's own tool flashes (core/BiosFlash.ps1): never started by VELOX
            $m.kind = 'usb-stick'; $m.name = [string]$Vendor.toolName; $m.automated = $false
            $m.text = 'VELOX lädt die Datei vom Hersteller, prüft sie und legt sie auf einen USB-Stick. Geflasht wird im BIOS mit dem Werkzeug des Herstellers – den letzten Druck machst du bewusst selbst.'
        }
        default { $m.kind = 'guided'; $m.automated = $false }
    }
    return $m
}

function Get-VxBiosVerifyText([string]$Kind) {
    switch ($Kind) {
        'windows-update' { return 'Die Signatur prüft Windows Update und das BIOS selbst (UEFI-Kapsel, vom Hersteller signiert).' }
        'dell-dup' { return 'Prüfsumme (MD5) aus dem Dell-Katalog und digitale Signatur von Dell (Authenticode) werden vor dem Start geprüft.' }
        'lenovo-package' { return 'SHA-256 des Pakets laut Lenovo-Katalog, SHA-256 des Installers und digitale Signatur von Lenovo werden vor dem Start geprüft.' }
        'hp-hpia' { return 'Der HP-Feed nennt MD5 und SHA-384 jeder Version; HP Image Assistant lädt und prüft das Paket selbst.' }
        'usb-stick' { return 'Die Datei kommt nur von der Seite des Herstellers (nur HTTPS). Wo der Hersteller eine Prüfsumme nennt, wird sie geprüft; außerdem prüft VELOX, ob die Datei zu deinem Board gehört, bevor der Stick angefasst wird.' }
    }
    return 'Keine automatische Prüfung – du lädst die Datei selbst direkt beim Hersteller.'
}

# ------------------------------------------------------------------ job: bios-update-check

function Get-VxBiosUpdateOfferFile {
    $suffix = ''
    if ($global:VxCtx.Simulate) { $suffix = '-sim' }
    return (Get-VxDataPath ('bios-update-offer' + $suffix + '.json'))
}

function Invoke-VxBiosUpdateCheckJob($Params) {
    $ctx = $global:VxCtx
    $udata = Get-VxBiosUpdateData
    Set-VxProgress 0.05 'Lese Mainboard und BIOS ...'
    $bdata = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $bdata
    $id = Get-VxBiosUpdateIdentity $raw $facts
    $vd = Get-VxProp $udata.vendors ([string]$id.vendor)
    if ($null -eq $vd) { $vd = $udata.vendors.generic }
    Test-VxCancel
    Set-VxProgress 0.12 ('Frage die offizielle Quelle: ' + [string]$vd.name + ' ...')
    $offer = Find-VxBiosLatest $id
    Test-VxCancel
    Set-VxProgress 0.7 'Prüfe, ob Windows Update ein Firmware-Update hat ...'
    $capsule = Get-VxFirmwareCapsuleInfo $true
    Test-VxCancel
    Set-VxProgress 0.88 'Prüfe, ob jetzt ein guter Zeitpunkt ist ...'
    $method = Get-VxBiosUpdateMethod $id $offer $capsule $vd $udata
    $env0 = Get-VxBiosUpdateEnv $facts
    $inBios = ((Test-VxBoardVendor ([string]$id.vendor)) -and $null -eq $capsule.windowsUpdate)
    $checks = @(Get-VxBiosUpdateChecks $env0 $vd $udata -FlashInBios:$inBios)
    # --- what is the status?
    $latest = $offer.latest
    $source = [ordered]@{ name = [string]$offer.sourceName; url = [string]$offer.sourceUrl; official = $true }
    if ($null -ne $capsule.windowsUpdate) {
        $w = $capsule.windowsUpdate
        $latest = [ordered]@{ version = [string]$w.version; date = [string]$w.date; fileName = ''; url = ''; size = 0; hashAlgo = ''; hash = ''; critical = $false; rollback = $false; infoUrl = ''; installCmd = ''; title = [string]$w.title }
        $source = [ordered]@{ name = [string]$udata.windowsUpdate.name; url = ''; official = $true }
    }
    $status = 'unknown'
    $cmp = $null
    if ($null -ne $latest) {
        if ((Test-VxBoardVendor ([string]$id.vendor)) -and $null -eq $capsule.windowsUpdate) { $cmp = Compare-VxBoardVersion ([string]$latest.version) ([string]$id.biosVersion) }
        else { $cmp = Compare-VxBiosVersion ([string]$latest.version) ([string]$id.biosVersion) }
    }
    if ($null -ne $capsule.windowsUpdate) { $status = 'update-available' }
    elseif ($offer.found) {
        if ($null -eq $cmp) { $status = 'unknown' } elseif ($cmp -gt 0) { $status = 'update-available' } else { $status = 'up-to-date' }
    } elseif ([string]$vd.source -eq 'manual') { $status = 'manual' }
    $reasonText = [string]$offer.reason
    if ($status -eq 'unknown' -and $offer.found -and -not $reasonText) { $reasonText = 'VELOX kann die neueste Version (' + [string]$latest.version + ') und deine (' + [string]$id.biosVersion + ') nicht sicher vergleichen, weil der Hersteller sie unterschiedlich schreibt. Schau selbst nach, ob eine neuere Datei da ist.' }
    # a Lenovo package only fits from certain versions
    $depNote = ''
    if ($status -eq 'update-available' -and [string]$id.vendor -eq 'lenovo' -and $null -eq $capsule.windowsUpdate -and $null -ne $offer.extra) {
        $pkg = Get-VxProp $offer.extra 'package'
        if (@($pkg.requiresLevels).Count -gt 0 -and -not (Test-VxLenovoLevel @($pkg.requiresLevels) ([string]$facts.bios.version))) {
            $depNote = 'Dieses Paket passt erst auf eine neuere Zwischenversion. Lenovo verlangt zuerst ein anderes Update – VELOX startet es deshalb nicht. Folge der Lenovo-Anleitung zu deiner Seriennummer.'
            $method.kind = 'guided'; $method.automated = $false; $method.reason = $depNote
        }
    }
    $blockers = @($checks | Where-Object { $_.state -eq 'fail' } | ForEach-Object { [string]$_.detail })
    $canOffer = ($status -eq 'update-available' -and [bool]$method.automated)
    $canStart = ($canOffer -and (Test-VxBiosChecksPass $checks))
    $token = ''
    $offerObj = [ordered]@{ latest = $latest }
    # ASUS / MSI / Gigabyte / ASRock: the way over a USB stick (VELOX prepares, the vendor's tool flashes)
    $flash = $null
    if (Test-VxBoardVendor ([string]$id.vendor) -and $null -eq $capsule.windowsUpdate) {
        $flash = Get-VxBiosFlashOffer $id $offer $facts $checks $capsule
        if ($offer.found -and $status -eq 'update-available') { $token = New-VxBiosUpdateToken $id $offerObj 'usb-stick' }
    }
    if ($canOffer) { $token = New-VxBiosUpdateToken $id $offerObj ([string]$method.kind) }
    $guided = $null
    if (-not [bool]$method.automated) {
        $guided = [ordered]@{ toolName = [string](Get-VxProp $vd 'toolName' ''); text = [string](Get-VxProp $vd 'text' ''); steps = @(@(Get-VxProp $vd 'guided' @()) | ForEach-Object { [string]$_ }); supportUrl = [string](Get-VxProp $vd 'supportUrl' ''); installUrl = [string]$method.installUrl; reason = [string]$method.reason }
        if (-not $guided.steps.Count -and [string]$id.vendor -in @('dell', 'hp', 'lenovo')) {
            $guided.steps = @('Öffne die offizielle Support-Seite deines Herstellers und gib dein Modell / deine Seriennummer ein.', 'Lade dort nur das BIOS-Update und folge der Anleitung des Herstellers.', 'Währenddessen den PC nicht ausschalten.')
        }
    }
    $bl = [ordered]@{ needed = ([string]$facts.bitlocker.state -eq 'on'); rebootCount = [int]$udata.checks.bitlockerSuspendReboots; recoveryUrl = 'https://aka.ms/myrecoverykey' }
    $now = Get-VxNowIso
    $res = [ordered]@{
        status = $status
        identity = [ordered]@{ vendor = $id.vendor; vendorName = $id.vendorName; model = $id.model; biosVersion = $id.biosVersion; biosDate = $id.biosDate; formFactor = $id.formFactor; biosMaker = $id.biosMaker }
        current = [ordered]@{ version = $id.biosVersion; date = $id.biosDate; ageMonths = $facts.bios.ageMonths }
        latest = $latest; source = $source; reason = $reasonText; flash = $flash
        changelog = [ordered]@{ plain = @($offer.plain); lines = @($offer.changelogLines); url = [string]$offer.changelogUrl; language = 'en' }
        verify = [ordered]@{ kind = [string]$method.kind; text = (Get-VxBiosVerifyText ([string]$method.kind)); algo = $(if ($null -ne $latest) { [string](Get-VxProp $latest 'hashAlgo' '') } else { '' }); expected = $(if ($null -ne $latest) { [string](Get-VxProp $latest 'hash' '') } else { '' }) }
        method = $method; checks = $checks; canOffer = $canOffer; canStart = $canStart; blockers = $blockers
        bitlocker = $bl; rescue = (Get-VxProp $vd 'rescue'); warning = $udata.warning; guided = $guided
        token = $token; checkedAt = $now; capsule = [ordered]@{ device = $capsule.device; searched = $capsule.searched; error = $capsule.error }
    }
    # the offer the apply job re-checks (never the checks themselves: they are read again at the click)
    try {
        Write-VxJsonFile -Path (Get-VxBiosUpdateOfferFile) -InputObject ([ordered]@{ token = $token; checkedAt = $now; vendor = $id.vendor; method = [string]$method.kind; identity = $res.identity; latest = $latest; extra = $(if ($null -ne $offer.extra) { Get-VxBiosOfferExtraForCache $offer.extra } else { $null }); source = $source })
    } catch { Write-VxFileLog 'warn' ('BIOS-Update: Angebot nicht gespeichert: ' + $_.Exception.Message) }
    $sum = 'BIOS-Update-Prüfung: ' + [string]$id.vendorName + ' ' + [string]$id.model + ', Version ' + [string]$id.biosVersion + ' – '
    switch ($status) {
        'update-available' { $sum += 'neue Version ' + [string]$latest.version + ' gefunden.' }
        'up-to-date' { $sum += 'schon aktuell.' }
        'manual' { $sum += 'keine offizielle Abfrage möglich (gefuehrter Weg).' }
        default { $sum += 'Version nicht sicher vergleichbar.' }
    }
    Write-VxLog 'info' $sum
    Set-VxProgress 1 'Fertig'
    return $res
}

# What the apply job may need again from the finder (the Lenovo package details), without anything huge.
function Get-VxBiosOfferExtraForCache($Extra) {
    $o = [ordered]@{}
    $pkg = Get-VxProp $Extra 'package'
    if ($null -ne $pkg) { $o['package'] = $pkg }
    foreach ($k in @('packageUrl', 'packageId', 'board')) { if (Test-VxProp $Extra $k) { $o[$k] = Get-VxProp $Extra $k } }
    return $o
}

# ------------------------------------------------------------------ executors

function Get-VxBiosUpdateWorkDir {
    $d = Get-VxDataPath 'bios-update'
    if (-not [IO.Directory]::Exists($d)) { [void][IO.Directory]::CreateDirectory($d) }
    return $d
}

function Get-VxWuFirmwareInstallScript([string]$Title) {
    $t = $Title.Replace("'", "''")
    return @"
`$title = '$t'
`$s = New-Object -ComObject Microsoft.Update.Session
`$r = `$s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver'")
`$col = New-Object -ComObject Microsoft.Update.UpdateColl
foreach (`$u in `$r.Updates) { if ([string]`$u.DriverClass -eq 'Firmware' -and [string]`$u.Title -eq `$title) { `$null = `$col.Add(`$u) } }
if (`$col.Count -ne 1) { Write-Output ('VXRESULT ' + (ConvertTo-Json -InputObject @{ ok = `$false; message = 'Windows Update bietet dieses Firmware-Update nicht mehr an.' } -Compress)); exit 0 }
`$d = `$s.CreateUpdateDownloader(); `$d.Updates = `$col; `$dr = `$d.Download()
if ([int]`$dr.ResultCode -ne 2) { Write-Output ('VXRESULT ' + (ConvertTo-Json -InputObject @{ ok = `$false; message = ('Das Firmware-Update ließ sich nicht laden (Code ' + [int]`$dr.ResultCode + ').') } -Compress)); exit 0 }
`$i = `$s.CreateUpdateInstaller(); `$i.Updates = `$col; `$ir = `$i.Install()
Write-Output ('VXRESULT ' + (ConvertTo-Json -InputObject @{ ok = ([int]`$ir.ResultCode -eq 2); resultCode = [int]`$ir.ResultCode; rebootRequired = [bool]`$ir.RebootRequired; message = '' } -Compress))
"@
}

# Every executor returns @{ ok; rebootRequired; message; exitCode }. In the Testmodus they only record the call.
function Invoke-VxBiosUpdateExecutor($Method, $Offer, [string]$Password) {
    $ctx = $global:VxCtx
    $res = @{ ok = $false; rebootRequired = $false; message = ''; exitCode = $null }
    $sim = Get-VxBiosSimAuto
    if ($ctx.Simulate -or -not $ctx.Windows) {
        if ($null -eq $sim) { throw 'Im Testmodus gibt es kein Update zum Einspielen.' }
        $ap = $sim.update.apply
        [void]$sim.calls.Add(('update ' + [string]$Method.kind + ' -> ' + [string]$Offer.latest.version))
        foreach ($p in @(0.3, 0.5, 0.7, 0.9)) { Test-VxCancel; Set-VxProgress $p ('[Testmodus] ' + [string]$Method.name + ' ...'); Start-Sleep -Milliseconds 60 }
        $res.exitCode = [int](Get-VxProp $ap 'exit' 0)
        if ($res.exitCode -eq 0 -or $res.exitCode -eq 2) {
            $res.ok = $true; $res.rebootRequired = $true
            $sim.updateStaged = @{ biosString = [string](Get-VxProp $sim.update 'latestBiosString' ([string]$Offer.latest.version)); date = [string]$Offer.latest.date; version = [string]$Offer.latest.version }
        } else { $res.message = [string](Get-VxProp $ap 'message' ('Das Update-Programm meldet Code ' + $res.exitCode + '.')) }
        return $res
    }
    $udata = Get-VxBiosUpdateData
    $vd = Get-VxProp $udata.vendors ([string]$Offer.vendor)
    $maxBytes = [long]$udata.checks.maxPackageMB * 1MB
    $dir = Get-VxBiosUpdateWorkDir
    switch ([string]$Method.kind) {
        'windows-update' {
            Set-VxProgress 0.4 'Windows Update lädt und installiert das Firmware-Update ...'
            $r = Invoke-VxIsolated -Script (Get-VxWuFirmwareInstallScript ([string]$Offer.latest.title)) -TimeoutSec 1800 -Step 'Windows Update installiert das Firmware-Update'
            $o = Get-VxIsolatedResult ([string]$r.output)
            if ($null -eq $o) { $res.message = 'Windows Update hat nicht geantwortet.'; return $res }
            $res.ok = [bool]$o.ok; $res.rebootRequired = ($res.ok); $res.message = [string](Get-VxProp $o 'message' '')
            $res.exitCode = Get-VxProp $o 'resultCode'
            if (-not $res.ok -and -not $res.message) { $res.message = 'Windows Update hat das Firmware-Update nicht installiert.' }
            return $res
        }
        'dell-dup' {
            $dest = [IO.Path]::Combine($dir, [string]$Offer.latest.fileName)
            try {
                $null = Save-VxOfficialDownload ([string]$Offer.latest.url) $dest @($vd.hosts) 'md5' ([string]$Offer.latest.hash) $maxBytes 'Dell-BIOS-Paket'
                Set-VxProgress 0.65 'Prüfe die digitale Signatur von Dell ...'
                $sg = Test-VxBiosSignature $dest ([string]$vd.signer)
                if (-not $sg.ok) { throw ('Die digitale Signatur ist nicht in Ordnung (' + [string]$sg.status + '). Die Datei wird nicht gestartet.') }
                Set-VxProgress 0.75 'Das Dell-Update-Paket bereitet das BIOS-Update vor ...'
                $args2 = @('/s')
                if ($Password) { $args2 += ('/p=' + $Password) }
                $r = Invoke-VxNative -FilePath $dest -Arguments $args2 -TimeoutSec 1200
                $res.exitCode = $r.ExitCode
                switch ([int]$r.ExitCode) {
                    0 { $res.ok = $true; $res.rebootRequired = $true }
                    2 { $res.ok = $true; $res.rebootRequired = $true }
                    6 { $res.ok = $true; $res.rebootRequired = $true }
                    7 { $res.message = 'Dell meldet: das BIOS-Passwort fehlt oder ist falsch.' }
                    8 { $res.message = 'Dell meldet: das ist keine neuere Version (Downgrade wird blockiert).' }
                    default { $res.message = ('Das Dell-Update-Paket meldet Code {0}.' -f $r.ExitCode) }
                }
            } finally { try { if ([IO.File]::Exists($dest)) { [IO.File]::Delete($dest) } } catch { $null = $_ } }
            return $res
        }
        'lenovo-package' {
            $pkg = Get-VxProp $Offer.extra 'package'
            $dest = [IO.Path]::Combine($dir, [string]$Offer.latest.fileName)
            $xdir = [IO.Path]::Combine($dir, 'lenovo-' + [string]$pkg.id)
            try {
                $null = Save-VxOfficialDownload ([string]$Offer.latest.url) $dest @($vd.hosts) 'sha256' ([string]$Offer.latest.hash) $maxBytes 'Lenovo-BIOS-Paket'
                Set-VxProgress 0.65 'Prüfe die digitale Signatur von Lenovo ...'
                $sg = Test-VxBiosSignature $dest ([string]$vd.signer)
                if (-not $sg.ok) { throw ('Die digitale Signatur ist nicht in Ordnung (' + [string]$sg.status + '). Die Datei wird nicht gestartet.') }
                if ([IO.Directory]::Exists($xdir)) { [IO.Directory]::Delete($xdir, $true) }
                [void][IO.Directory]::CreateDirectory($xdir)
                Set-VxProgress 0.7 'Entpacke das Lenovo-Paket ...'
                $ex = Invoke-VxNative -FilePath $dest -Arguments @('/VERYSILENT', ('/DIR=' + $xdir), '/EXTRACT=YES') -TimeoutSec 300
                if ($ex.ExitCode -ne 0) { throw ('Das Lenovo-Paket ließ sich nicht entpacken (Code ' + $ex.ExitCode + ').') }
                $cmd = [string]$Offer.latest.installCmd
                $mm = [regex]::Match($cmd, '(?i)^%PACKAGEPATH%\\(?<exe>[A-Za-z0-9_.-]+)(?<args>(\s+-[a-z])*)$')
                if (-not $mm.Success) { throw 'Der Installationsbefehl im Paket ist nicht erlaubt.' }
                $exe = [IO.Path]::Combine($xdir, $mm.Groups['exe'].Value)
                if (-not [IO.File]::Exists($exe)) { throw 'Das Lenovo-Paket enthält das Update-Programm nicht.' }
                $a = @(($mm.Groups['args'].Value.Trim()) -split '\s+' | Where-Object { $_ })
                Set-VxProgress 0.8 'Das Lenovo-Programm bereitet das BIOS-Update vor ...'
                $r = Invoke-VxNative -FilePath $exe -Arguments $a -TimeoutSec 1200
                $res.exitCode = $r.ExitCode
                if (@(0, 1) -contains [int]$r.ExitCode) { $res.ok = $true; $res.rebootRequired = $true } else { $res.message = ('Das Lenovo-Update-Programm meldet Code {0}.' -f $r.ExitCode) }
            } finally {
                try { if ([IO.File]::Exists($dest)) { [IO.File]::Delete($dest) } } catch { $null = $_ }
                try { if ([IO.Directory]::Exists($xdir)) { [IO.Directory]::Delete($xdir, $true) } } catch { $null = $_ }
            }
            return $res
        }
        'hp-hpia' {
            $rep = [IO.Path]::Combine($dir, 'hpia-report')
            [void][IO.Directory]::CreateDirectory($rep)
            Set-VxProgress 0.5 'HP Image Assistant sucht und installiert das BIOS-Update ...'
            $r = Invoke-VxNative -FilePath ([string]$Method.toolPath) -Arguments @('/Operation:Analyze', '/Category:BIOS', '/Action:Install', '/Silent', ('/ReportFolder:' + $rep), ('/SoftpaqDownloadFolder:' + $dir)) -TimeoutSec 1800
            $res.exitCode = $r.ExitCode
            switch ([int]$r.ExitCode) {
                0 { $res.ok = $true; $res.rebootRequired = $true }
                3010 { $res.ok = $true; $res.rebootRequired = $true }
                256 { $res.message = 'HP Image Assistant hat für diesen PC kein BIOS-Update gefunden.' }
                default { $res.message = ('HP Image Assistant meldet Code {0}.' -f $r.ExitCode) }
            }
            return $res
        }
    }
    $res.message = 'Dieser Weg wird von VELOX nicht gestartet.'
    return $res
}

# ------------------------------------------------------------------ job: bios-update-apply

# params { confirm: true, acknowledged: true, token, password? }
function Invoke-VxBiosUpdateApplyJob($Params) {
    $ctx = $global:VxCtx
    $password = [string](Get-VxProp $Params 'password' '')
    try { if ($Params -is [System.Collections.IDictionary] -and $Params.Contains('password')) { $Params['password'] = $null } } catch { $null = $_ }
    if (-not [bool](Get-VxProp $Params 'confirm' $false) -or -not [bool](Get-VxProp $Params 'acknowledged' $false)) { throw 'Bitte bestätige das BIOS-Update ausdrücklich und bestätige, dass du die Warnung gelesen hast.' }
    $udata = Get-VxBiosUpdateData
    $f = Get-VxBiosUpdateOfferFile
    if (-not [IO.File]::Exists($f)) { throw 'Es liegt kein geprüftes Angebot vor. Prüfe zuerst auf ein BIOS-Update.' }
    $offer = Read-VxJsonFile $f
    $token = [string](Get-VxProp $Params 'token' '')
    if (-not $token -or $token -ne [string]$offer.token) { throw 'Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.' }
    $ageH = ((Get-Date) - [datetime]::Parse([string]$offer.checkedAt, [Globalization.CultureInfo]::InvariantCulture)).TotalHours
    if ($ageH -gt [double]$udata.checks.offerMaxAgeHours -or $ageH -lt -1) { throw 'Das Angebot ist älter als ein Tag. Prüfe noch einmal auf ein BIOS-Update.' }
    Set-VxProgress 0.05 'Prüfe noch einmal alles ...'
    $bdata = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $bdata
    $id = Get-VxBiosUpdateIdentity $raw $facts
    if ([string]$id.vendor -ne [string]$offer.vendor -or [string]$id.biosVersion -ne [string]$offer.identity.biosVersion) { throw 'Der PC oder die BIOS-Version hat sich seit der Prüfung geändert. Prüfe noch einmal.' }
    $vd = Get-VxProp $udata.vendors ([string]$id.vendor)
    if ($null -eq $vd) { $vd = $udata.vendors.generic }
    $env0 = Get-VxBiosUpdateEnv $facts
    $checks = @(Get-VxBiosUpdateChecks $env0 $vd $udata)
    if (-not (Test-VxBiosChecksPass $checks)) {
        Write-VxLog 'warn' 'BIOS-Update: nicht gestartet – eine Sicherheitsprüfung ist nicht bestanden.'
        Set-VxProgress 1 'Nicht gestartet'
        return [ordered]@{ ok = $false; started = $false; blocked = $true; checks = $checks; blockers = @($checks | Where-Object { $_.state -eq 'fail' } | ForEach-Object { [string]$_.detail }); message = 'Das BIOS-Update wurde nicht gestartet, weil eine Sicherheitsprüfung nicht bestanden ist.' }
    }
    $kind = [string]$offer.method
    if (@('windows-update', 'dell-dup', 'lenovo-package', 'hp-hpia') -notcontains $kind) { throw 'Für diesen PC startet VELOX kein BIOS-Update – es gibt nur die Anleitung.' }
    $method = [ordered]@{ kind = $kind; name = $kind; toolPath = '' }
    if ($kind -eq 'hp-hpia') {
        $m2 = Get-VxBiosUpdateMethod $id ([ordered]@{ found = $true; latest = $offer.latest; extra = $offer.extra }) ([ordered]@{ windowsUpdate = $null }) $vd $udata
        if ($m2.kind -ne 'hp-hpia' -or -not $m2.automated) { throw 'HP Image Assistant ist nicht (mehr) installiert.' }
        $method = $m2
    }
    $offerFull = [ordered]@{ vendor = [string]$id.vendor; latest = $offer.latest; extra = $offer.extra }
    # --- BitLocker
    $paused = $false
    if ([string]$facts.bitlocker.state -eq 'on') {
        $n = [int]$udata.checks.bitlockerSuspendReboots
        Set-VxProgress 0.12 ('Pausiere BitLocker für die nächsten ' + $n + ' Neustarts ...')
        if ($ctx.Simulate) { Write-VxLog 'info' ('[Testmodus] BitLocker würde für ' + $n + ' Neustarts pausiert.'); $paused = $true; $sim0 = Get-VxBiosSimAuto; if ($null -ne $sim0) { [void]$sim0.calls.Add('suspend-bitlocker ' + $n) } }
        else {
            $ok = $false
            try { $ok = Suspend-VxBitLockerFor $n } catch { $ok = $false }
            if (-not $ok) { throw 'BitLocker konnte nicht pausiert werden – es wurde nichts am BIOS geändert. Halte deinen Wiederherstellungsschlüssel bereit (aka.ms/myrecoverykey) oder pausiere BitLocker selbst und versuche es noch einmal.' }
            $paused = $true
        }
        Write-VxLog 'ok' ('BitLocker ist für die nächsten ' + $n + ' Neustarts pausiert und schaltet sich danach von selbst wieder ein.')
    }
    $bootAt = Get-VxBiosBootTimeIso
    Write-VxLog 'info' ('BIOS-Update: starte den offiziellen Weg „' + $kind + '“ (' + [string]$id.vendorName + ' ' + [string]$id.model + ', ' + [string]$id.biosVersion + ' -> ' + [string]$offer.latest.version + ').')
    $r = Invoke-VxBiosUpdateExecutor $method $offerFull $password
    $password = ''
    if (-not $r.ok) {
        Write-VxLog 'warn' ('BIOS-Update: nicht eingespielt: ' + [string]$r.message)
        Set-VxProgress 1 'Fehlgeschlagen'
        return [ordered]@{ ok = $false; started = $true; blocked = $false; message = [string]$r.message; exitCode = $r.exitCode; bitlockerPaused = $paused; checks = $checks }
    }
    # remember what to verify after the restart
    $l = Read-VxBiosLedger
    $l['update'] = [ordered]@{ method = $kind; vendor = [string]$id.vendor; title = ([string]$id.vendorName + ' ' + [string]$id.model); fromVersion = [string]$id.biosVersion; expectedVersion = [string]$offer.latest.version; startedAt = (Get-VxNowIso); bootAtStart = [string]$bootAt; status = 'pending'; resultText = '' }
    Save-VxBiosLedger $l
    Write-VxLog 'ok' 'BIOS-Update vorbereitet. Starte den PC jetzt neu – das BIOS wird beim Neustart eingespielt. Dabei nichts ausschalten.'
    Set-VxProgress 1 'Fertig'
    return [ordered]@{
        ok = $true; started = $true; blocked = $false; rebootRequired = [bool]$r.rebootRequired; bitlockerPaused = $paused; method = $kind
        message = 'Das BIOS-Update ist vorbereitet. Starte den PC jetzt neu (Neustart, nicht Herunterfahren). Beim Neustart wird das BIOS eingespielt: der PC startet ein- bis zweimal von selbst neu und der Bildschirm bleibt eine Weile schwarz – nichts ausschalten. VELOX prüft danach selbst, welche Version jetzt installiert ist.'
        fromVersion = [string]$id.biosVersion; expectedVersion = [string]$offer.latest.version
    }
}

# ------------------------------------------------------------------ verification after the restart

# $U: ledger.update; $Facts: fresh facts; $Boot: last boot ISO. -> @{ state: verified | failed | waiting; text; now; expected; before }
function Get-VxBiosUpdateVerification($U, $Facts, [string]$Boot) {
    $now = [string]$Facts.bios.version
    $from = [string]$U.fromVersion
    $exp = [string]$U.expectedVersion
    $o = [ordered]@{ state = 'waiting'; text = ''; now = $now; expected = $exp; before = $from }
    $meth = [string](Get-VxProp $U 'method' '')
    $changed = ((Compare-VxBiosVersionFor $meth $now $from) -ne 0)
    if ($null -eq (Compare-VxBiosVersionFor $meth $now $from)) { $changed = ($now -ne $from) }
    $reb = Test-VxBiosRebootedSince ([string]$U.bootAtStart) $Boot
    if ($changed) {
        $cmp = $null
        if ($exp) { $cmp = Compare-VxBiosVersionFor $meth $now $exp }
        if ($exp -and $null -ne $cmp -and $cmp -lt 0) {
            $o.state = 'failed'
            $o.text = ('Die BIOS-Version hat sich geändert (jetzt {0}, vorher {1}), ist aber nicht die erwartete {2}.' -f $now, $from, $exp)
        } else {
            $o.state = 'verified'
            $o.text = ('BIOS-Update erfolgreich: jetzt Version {0} (vorher {1}).' -f $now, $from)
        }
        return $o
    }
    if ($reb -eq $true) {
        $o.state = 'failed'
        $o.text = ('Nach dem Neustart steht noch Version {0}. Das Update wurde nicht eingespielt – manche Updates brauchen einen zweiten Neustart. Prüfe in ein paar Minuten noch einmal; bleibt es so, wiederhole das Update oder folge der Anleitung des Herstellers.' -f $now)
        return $o
    }
    $o.text = 'Noch nicht neu gestartet. Starte den PC neu (Neustart, nicht Herunterfahren), damit das BIOS eingespielt wird.'
    return $o
}
