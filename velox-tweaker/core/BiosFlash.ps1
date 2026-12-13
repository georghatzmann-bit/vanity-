# VELOX - core/BiosFlash.ps1
# BIOS-Update fuer Mainboards (ASUS, MSI, Gigabyte, ASRock), Teil 5: der Weg zum Stick.
#
#   VELOX FLASHT NIE SELBST. Es bereitet vor: neueste Datei vom Hersteller laden und pruefen, einen USB-Stick
#   (nur Wechseldatenträger, nie die Systemplatte, nie eine feste Platte) auf FAT32 formatieren, die Datei darauf legen -
#   und startet auf Wunsch neu ins BIOS. Das Flashen selbst macht der Nutzer mit dem Werkzeug des Herstellers im BIOS
#   (EZ Flash / M-FLASH / Q-Flash / Instant Flash) oder mit dem Flashback-Knopf. Danach prueft bios-recheck die Version.
#
#   bios-usb-list      { }                    Wechseldatenträger auflisten (nur lesen)
#   bios-usb-prepare   { confirm, acknowledged, drive, serial, source, target, token?, downloadPath? }
#                                              Datei holen + pruefen, DANN (erst dann) Stick formatieren + Datei kopieren
#   bios-tool-open     { tool }               das installierte Hersteller-Programm oeffnen (kein Fernsteuern)
#   bios-file-fetch    { token }              die geprüfte Datei ehrlich vom Hersteller laden (eigener User-Agent 'VELOX', kein
#                                              Browser-Theater) und in VELOX' BIOS-Ordner legen. Lehnt der Hersteller ab, kommt
#                                              { refused, handoff } zurück: die genaue BIOS-Seite fürs eine Klicken im Browser.
#   bios-download-poll { }                    nur lesen: liegt die passende Datei schon da? (die UI fragt alle paar Sekunden)
# Nur Funktionsdefinitionen.

# ------------------------------------------------------------------ simulated stick / tools (Testmodus)

# fixture: update.board = { drives: [ { kind, letter, label, sizeBytes, fs, serial } ], tools: { id: { installed } }, zip: [ { name, size } ],
#                           hash: ok|wrong, downloadFails, formatFails }
function Get-VxBiosSimBoard {
    $sim = $null
    try { $sim = Get-VxBiosSimAuto } catch { $sim = $null }
    if ($null -eq $sim -or -not $sim.ContainsKey('update') -or $null -eq $sim.update -or -not $sim.update.ContainsKey('board')) { return $null }
    return $sim.update.board
}

function Test-VxBiosFlashSimulated { return ($global:VxCtx.Simulate -or -not $global:VxCtx.Windows) }

# ------------------------------------------------------------------ the sticks

function Format-VxStickSize([double]$Bytes) {
    # always German ("14,8 GB"), whatever the PC's culture: the test snapshots must not depend on it
    if ($Bytes -ge 1GB) { return ((Format-VxNumber ($Bytes / 1GB) 1) + ' GB').Replace(',0 GB', ' GB') }
    return ((Format-VxNumber ($Bytes / 1MB) 0) + ' MB')
}

# Removable drives only. A system drive and fixed disks never show up, not even greyed out. A removable drive that cannot be
# used (too big for FAT32, empty card reader) is listed with the reason, so "my 64 GB stick is missing" has an answer.
# -> [ { letter; label; sizeBytes; sizeText; fs; serial; eligible; reason } ]
function Get-VxBiosUsbDrives {
    $ctx = $global:VxCtx
    $bd = Get-VxBoardFlashData
    $maxBytes = [int64]([int](Get-VxProp $bd.usb 'maxStickGB' 32)) * 1GB
    $sysDrive = ([string]$env:SystemDrive).TrimEnd('\').ToUpperInvariant()
    if (-not $sysDrive) { $sysDrive = 'C:' }
    $rows = New-Object System.Collections.ArrayList
    $src = @()
    if (Test-VxBiosFlashSimulated) {
        $bs = Get-VxBiosSimBoard
        if ($null -ne $bs) { foreach ($d in @($bs.drives)) { $src += @{ kind = [string](Get-VxProp $d 'kind' 'removable'); letter = [string]$d.letter; label = [string](Get-VxProp $d 'label' ''); size = [int64](Get-VxProp $d 'sizeBytes' 0); fs = [string](Get-VxProp $d 'fs' ''); serial = [string](Get-VxProp $d 'serial' ''); bus = [string](Get-VxProp $d 'bus' 'USB') } } }
        $sysDrive = 'C:'
    } else {
        foreach ($d in @(Get-VxCim 'Win32_LogicalDisk' 'root/cimv2' 'DriveType=2')) {
            $bus = ''
            try {
                $letter = ([string]$d.DeviceID).Substring(0, 1)
                $bus = [string](Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop).BusType
            } catch { $bus = '' }
            $src += @{ kind = 'removable'; letter = [string]$d.DeviceID; label = [string]$d.VolumeName; size = [int64](Get-VxProp $d 'Size' 0); fs = [string]$d.FileSystem; serial = [string]$d.VolumeSerialNumber; bus = $bus }
        }
    }
    foreach ($d in $src) {
        if ([string]$d.kind -ne 'removable') { continue }
        $l = ([string]$d.letter).ToUpperInvariant()
        if ($l -notmatch '^[A-Z]:$') { continue }
        if ($l -eq $sysDrive) { continue }
        # a removable-looking drive that Windows says is not on USB (an internal disk, a virtual drive) is never offered
        if ([string]$d.bus -and [string]$d.bus -notmatch '(?i)^(USB|SD|MMC|7)$') { continue }
        $eligible = $true; $reason = ''
        if ([int64]$d.size -le 0) { $eligible = $false; $reason = 'Kein Datenträger eingelegt.' }
        elseif ([int64]$d.size -gt $maxBytes) { $eligible = $false; $reason = ('Größer als {0} GB – Windows kann so große Sticks nicht als FAT32 formatieren, und das BIOS liest FAT32. Nimm einen kleineren Stick.' -f [int](Get-VxProp $bd.usb 'maxStickGB' 32)) }
        [void]$rows.Add([ordered]@{ letter = $l; label = [string]$d.label; sizeBytes = [int64]$d.size; sizeText = (Format-VxStickSize ([double]$d.size)); fs = [string]$d.fs; serial = [string]$d.serial; eligible = $eligible; reason = $reason })
    }
    return $rows.ToArray()
}

function Invoke-VxBiosUsbListJob($Params) {
    Set-VxProgress 0.3 'Suche USB-Sticks ...'
    $d = @(Get-VxBiosUsbDrives)
    $bd = Get-VxBoardFlashData
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ drives = $d; maxStickGB = [int](Get-VxProp $bd.usb 'maxStickGB' 32); warning = [string]$bd.usb.warning; checkedAt = (Get-VxNowIso) }
}

# ------------------------------------------------------------------ vendor programs (Armoury Crate, MSI Center, ...)

# -> [ { id; name; installed; openable; where } ]
function Get-VxBiosFlashTools($Bv) {
    $out = New-Object System.Collections.ArrayList
    $bs = $null
    if (Test-VxBiosFlashSimulated) { $bs = Get-VxBiosSimBoard }
    foreach ($t in @(Get-VxProp $Bv 'tools' @())) {
        $inst = $false; $how = ''; $target = ''
        if (Test-VxBiosFlashSimulated) {
            if ($null -ne $bs -and (Test-VxProp $bs 'tools') -and (Test-VxProp $bs.tools ([string]$t.id))) { $inst = [bool](Get-VxProp (Get-VxProp $bs.tools ([string]$t.id)) 'installed' $false); if ($inst) { $how = 'sim'; $target = 'sim' } }
        } else {
            $r = Find-VxBiosFlashTool $t
            if ($null -ne $r) { $inst = $true; $how = [string]$r.how; $target = [string]$r.target }
        }
        [void]$out.Add([ordered]@{ id = [string]$t.id; name = [string]$t.name; installed = $inst; openable = ($inst -and [bool]$target); where = [string]$t.where; how = $how })
    }
    return $out.ToArray()
}

# Real PC: a Store app (Armoury Crate, MSI Center) or a classic program (uninstall list). Only programs inside Program Files count.
# -> @{ how = 'appx' | 'exe'; target = AppUserModelId | exe path } or $null
function Find-VxBiosFlashTool($T) {
    try {
        $appx = [string](Get-VxProp $T 'appx' '')
        if ($appx) {
            $p = @(Get-AppxPackage -Name $appx -ErrorAction Stop)
            if ($p.Count -gt 0) { return @{ how = 'appx'; target = ([string]$p[0].PackageFamilyName + '!' + [string](Get-VxProp $T 'appId' 'App')) } }
        }
    } catch { $null = $_ }
    try {
        $rx = [string](Get-VxProp $T 'registry' '')
        if ($rx) {
            $pf = @([string]$env:ProgramFiles, [string]${env:ProgramFiles(x86)}) | Where-Object { $_ }
            foreach ($key in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
                foreach ($e in @(Get-ItemProperty -Path $key -ErrorAction SilentlyContinue)) {
                    $dn = [string](Get-VxProp $e 'DisplayName' '')
                    if (-not $dn -or -not [regex]::IsMatch($dn, $rx)) { continue }
                    $loc = [string](Get-VxProp $e 'InstallLocation' '')
                    if (-not $loc) { continue }
                    $full = [IO.Path]::GetFullPath($loc)
                    $inPf = $false
                    foreach ($root in $pf) { if ($full.StartsWith([IO.Path]::GetFullPath($root), [StringComparison]::OrdinalIgnoreCase)) { $inPf = $true } }
                    if (-not $inPf) { continue }
                    foreach ($x in @(Get-VxProp $T 'exeNames' @())) {
                        $c = [IO.Path]::Combine($full, [string]$x)
                        if ([IO.File]::Exists($c)) { return @{ how = 'exe'; target = $c } }
                    }
                }
            }
        }
    } catch { $null = $_ }
    return $null
}

# params { tool } - opens the installed vendor program. Nothing is clicked for the user, nothing is remote-controlled.
function Invoke-VxBiosToolOpenJob($Params) {
    $ctx = $global:VxCtx
    $id = [string](Get-VxProp $Params 'tool' '')
    $bf = Get-VxBoardFlashData
    $bdata = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $bdata
    $ident = Get-VxBiosUpdateIdentity $raw $facts
    if (-not (Test-VxBoardVendor ([string]$ident.vendor))) { throw 'Für diesen PC gibt es kein Hersteller-Programm, das VELOX öffnet.' }
    $bv = Get-VxProp $bf.vendors ([string]$ident.vendor)
    $t = @(@(Get-VxProp $bv 'tools' @()) | Where-Object { [string]$_.id -eq $id })
    if ($t.Count -eq 0) { throw 'Dieses Programm gehört nicht zu deinem Mainboard.' }
    $tool = @(Get-VxBiosFlashTools $bv | Where-Object { $_.id -eq $id })[0]
    if ($null -eq $tool -or -not $tool.installed) { throw ($t[0].name + ' ist auf diesem PC nicht installiert. VELOX installiert so etwas nicht selbst.') }
    $sim = $null
    try { $sim = Get-VxBiosSimAuto } catch { $sim = $null }
    if (Test-VxBiosFlashSimulated) {
        if ($null -ne $sim) { [void]$sim.calls.Add('open-tool ' + $id) }
        Write-VxLog 'info' ('[Testmodus] ' + $t[0].name + ' würde geöffnet.')
    } else {
        $r = Find-VxBiosFlashTool $t[0]
        if ($null -eq $r) { throw ($t[0].name + ' ließ sich nicht finden.') }
        if ([string]$r.how -eq 'appx') { Start-Process -FilePath (Get-VxSystemTool 'explorer.exe') -ArgumentList ('shell:AppsFolder\' + [string]$r.target) | Out-Null }
        else { Start-Process -FilePath ([string]$r.target) | Out-Null }
        Write-VxLog 'ok' ($t[0].name + ' ist geöffnet. VELOX bedient es nicht – folge dort dem Hinweis.')
    }
    return [ordered]@{ ok = $true; tool = $id; name = [string]$t[0].name; where = [string]$t[0].where; simulated = (Test-VxBiosFlashSimulated) }
}

# ------------------------------------------------------------------ what the update card shows (part of bios-update-check)

# VELOX's own folder for BIOS files it fetched itself (honest download, checksum checked). One sidecar <name>.velox.json per file.
function Get-VxBiosFilesDir { return (Get-VxDataPath 'bios-files') }

# The exact BIOS page of this board on the vendor's site (the BIOS tab, not the start page). Falls back to the general support page.
function Get-VxBoardBiosPageUrl($Identity, $Bv) {
    if ($null -eq $Bv) { return '' }
    $t = [string](Get-VxProp $Bv 'biosPage' '')
    $need = @()
    if ($t.Contains('{model}')) { $need += [string]$Identity.model }
    if ($t.Contains('{slug}')) { $need += [string]$Identity.slug }
    if ($t.Contains('{platform}')) { $need += [string]$Identity.platform }
    if ($t -and -not (@($need | Where-Object { -not $_ }).Count)) { return (Get-VxBoardFeedUrlFrom $t $Identity) }
    $sp = [string](Get-VxProp $Bv 'supportPage' '')
    if ($sp -and [string]$Identity.slug -and [string]$Identity.model) { return (Get-VxBoardFeedUrlFrom $sp $Identity) }
    return [string]$Bv.supportUrl
}

# A BIOS package for this board: what VELOX fetched itself (bios-files) or what the user downloaded in the browser (Download folder).
# -> [ { name; path; modified; sizeText; version; fits; reason; origin: velox|downloads; hashChecked } ], best first (fits, newest version, newest file)
function Get-VxBoardDownloadsCandidates($Identity, [string]$Vendor) {
    $bf = Get-VxBoardFlashData
    $out = New-Object System.Collections.ArrayList
    $dl = $null
    try { $dl = Get-VxDoctorDownloadsDir } catch { $dl = $null }
    if (Test-VxBiosFlashSimulated) { $bs = Get-VxBiosSimBoard; if ($null -ne $bs -and (Test-VxProp $bs 'downloadsDir')) { $dl = [string]$bs.downloadsDir } }
    $maxAge = [int](Get-VxProp $bf.fallback 'maxAgeDays' 14)
    $cutoff = (Get-Date).AddDays(-$maxAge)
    $maxBytes = [int64]([int](Get-VxProp $bf.usb 'maxPackageMB' 64)) * 1MB
    $own = Get-VxBiosFilesDir
    foreach ($src in @(@{ dir = $own; origin = 'velox' }, @{ dir = $dl; origin = 'downloads' })) {
        $dir = [string]$src.dir
        if (-not $dir -or -not [IO.Directory]::Exists($dir)) { continue }
        $n = 0
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 60)) {
            if ($f.LastWriteTime -lt $cutoff -or $f.Length -gt $maxBytes -or $f.Length -lt 200) { continue }
            $nk = ConvertTo-VxBoardKey $f.Name
            $hit = ($Identity.key -and $nk.IndexOf([string]$Identity.key, [StringComparison]::Ordinal) -ge 0)
            if (-not $hit -and $Identity.msCode -and $f.Name.ToUpperInvariant().StartsWith([string]$Identity.msCode)) { $hit = $true }
            $hashChecked = $false
            if ($src.origin -eq 'velox') {
                # VELOX's own folder: the sidecar names the board and says whether the vendor's checksum matched
                $side = $f.FullName + '.velox.json'
                if (-not [IO.File]::Exists($side)) { continue }
                $meta = $null
                try { $meta = Read-VxJsonFile $side } catch { $meta = $null }
                if ($null -eq $meta) { continue }
                if ([string](Get-VxProp $meta 'boardKey' '') -ne [string]$Identity.key) { continue }
                $hit = $true
                $hashChecked = [bool](Get-VxProp $meta 'hashChecked' $false) -and ([string](Get-VxProp $meta 'sha256' '') -eq (Get-VxBiosHashHex $f.FullName 'sha256'))
            }
            if (-not $hit) { continue }
            $fit = Test-VxBoardZipFit $f.FullName $Vendor $Identity
            [void]$out.Add([ordered]@{ name = $f.Name; path = $f.FullName; modified = $f.LastWriteTime.ToString('yyyy-MM-ddTHH:mm:ss'); sizeText = (Format-VxStickSize ([double]$f.Length)); version = (Get-VxBoardZipVersion $Vendor $f.Name); fits = [bool]$fit.ok; reason = [string]$fit.reason; origin = [string]$src.origin; hashChecked = $hashChecked })
            $n++
            if ($n -ge 5) { break }
        }
    }
    return @(Sort-VxBoardCandidates $out.ToArray())
}

# Best first: a fitting file before one that does not fit, then the newest version (as the vendor counts), then the newest file.
function Sort-VxBoardCandidates($List) {
    $a = New-Object System.Collections.ArrayList
    foreach ($x in @($List)) { if ($null -ne $x) { [void]$a.Add($x) } }
    # small lists (at most 10) - a plain insertion sort keeps the vendor's own version order without a sort key
    for ($i = 1; $i -lt $a.Count; $i++) {
        $j = $i
        while ($j -gt 0 -and (Test-VxBoardCandidateBefore $a[$j] $a[$j - 1])) { $t = $a[$j]; $a[$j] = $a[$j - 1]; $a[$j - 1] = $t; $j-- }
    }
    return $a.ToArray()
}

function Test-VxBoardCandidateBefore($X, $Y) {
    if ([bool]$X.fits -ne [bool]$Y.fits) { return [bool]$X.fits }
    $c = $null
    if ([string]$X.version -and [string]$Y.version) { try { $c = Compare-VxBoardVersion ([string]$X.version) ([string]$Y.version) } catch { $c = $null } }
    if ($null -ne $c -and [int]$c -ne 0) { return ([int]$c -gt 0) }
    return ([string]$X.modified -gt [string]$Y.modified)
}

# The version a vendor writes into the package name.
function Get-VxBoardZipVersion([string]$Vendor, [string]$Name) {
    switch ($Vendor) {
        'asus' { $m = [regex]::Match($Name, '(?i)-ASUS-(\d+)\.zip$'); if ($m.Success) { return $m.Groups[1].Value } }
        'msi' { $m = [regex]::Match($Name, '^[0-9A-Za-z]{4}v([0-9A-Za-z]+)\.zip$'); if ($m.Success) { return $m.Groups[1].Value } }
        'gigabyte' { $m = [regex]::Match($Name, '(?i)[_-]([a-z]\d+[a-z]?)\.zip$'); if ($m.Success) { return $m.Groups[1].Value } }
        'asrock' { $m = [regex]::Match($Name, '\(\s*(\d+(?:\.\d+)+)\s*\)'); if ($m.Success) { return $m.Groups[1].Value } }
    }
    return ''
}

# Does this zip (looked into, not unpacked) hold the BIOS of this board? -> @{ ok; reason }
function Test-VxBoardZipFit([string]$ZipPath, [string]$Vendor, $Identity) {
    $res = @{ ok = $false; reason = '' }
    try {
        try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue } catch { $null = $_ }
        $z = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
        try {
            $files = @($z.Entries | Where-Object { $_.Name } | ForEach-Object { [ordered]@{ name = [string]$_.Name; size = [int64]$_.Length } })
        } finally { $z.Dispose() }
        $latest = [ordered]@{ fileName = [IO.Path]::GetFileName($ZipPath) }
        $r = Test-VxBoardFileFit $Vendor $Identity $latest $files
        $res.ok = [bool]$r.ok; $res.reason = [string]$r.reason
    } catch { $res.reason = 'Die Datei ist kein gültiges ZIP-Paket.' }
    return $res
}

# One object for the card: the ways, the three big steps, the sticks, the exact keys in the BIOS. $Offer may be "not found".
function Get-VxBiosFlashOffer($Identity, $Offer, $Facts, $Checks, $Capsule) {
    $bf = Get-VxBoardFlashData
    $v = [string]$Identity.vendor
    $bv = Get-VxProp $bf.vendors $v
    $found = [bool]$Offer.found
    $tools = @(Get-VxBiosFlashTools $bv)
    $drives = @(Get-VxBiosUsbDrives)
    $latest = $Offer.latest
    $board = Get-VxProp (Get-VxProp $Offer 'extra') 'board'
    $fbName = ''
    if ($found) { $fbName = Get-VxBoardFlashbackName $v $bf $Offer }
    $fl = Get-VxProp $bv 'flashback'
    $flash = [ordered]@{
        enabled = $true; vendor = $v; vendorName = [string]$bv.name; found = $found
        recommended = 'usb'
        ways = @(
            [ordered]@{ id = 'usb'; name = 'USB-Stick (empfohlen)'; text = ('VELOX legt die geprüfte Datei auf einen Stick. Geflasht wird im BIOS mit „' + [string]$bv.biosFlash.name + '“ – ohne Windows-Programm dazwischen, das ist der sicherste Weg.'); recommended = $true },
            [ordered]@{ id = 'tool'; name = ('Hersteller-Programm' + $(if (@($tools).Count -gt 0) { ' (' + ((@($tools | ForEach-Object { $_.name })) -join ' / ') + ')' } else { '' })); text = [string](Get-VxProp $bv 'toolHint' ''); recommended = $false; available = (@($tools).Count -gt 0) }
        )
        tools = $tools
        file = $(if ($found) { [ordered]@{ name = [string]$latest.fileName; version = [string]$latest.version; date = [string]$latest.date; size = [int64]$latest.size; hashAlgo = [string]$latest.hashAlgo; hasChecksum = [bool][string]$latest.hash; verifiedFeed = [bool](Get-VxProp $board 'verified' $false) } } else { $null })
        flashbackName = $fbName
        flashback = $(if ($null -ne $fl) { [ordered]@{ name = [string]$fl.name; available = [string]$fl.available; steps = @($fl.steps | ForEach-Object { [string]$_ }); fileName = $fbName; possible = [bool]$fbName } } else { $null })
        biosFlash = [ordered]@{ name = [string]$bv.biosFlash.name; biosKey = [string]$bv.biosFlash.biosKey; steps = @($bv.biosFlash.keys | ForEach-Object { [string]$_ }) }
        steps = @(
            [ordered]@{ n = 1; who = 'velox'; title = 'Stick vorbereiten'; text = 'Du wählst den Stick, VELOX lädt die Datei vom Hersteller, prüft sie, formatiert den Stick und legt die Datei darauf.' },
            [ordered]@{ n = 2; who = 'velox'; title = 'Neustart ins BIOS'; text = 'Ein Klick: der PC startet neu und öffnet direkt das BIOS (BitLocker wird vorher pausiert).' },
            [ordered]@{ n = 3; who = 'you'; title = ('Im BIOS flashen – ' + [string]$bv.biosFlash.name); text = 'Zwei, drei Tasten im BIOS. Den letzten Druck machst du bewusst selbst – so bleibt nichts im Verborgenen, und du kannst bis dahin abbrechen.' }
        )
        drives = $drives; maxStickGB = [int](Get-VxProp $bf.usb 'maxStickGB' 32); stickWarning = [string]$bf.usb.warning
        downloads = $(if ($found) { @() } else { @(Get-VxBoardDownloadsCandidates $Identity $v) })
        folderHint = [string]$bf.fallback.folderHint
        supportUrl = (Get-VxBoardBiosPageUrl $Identity $bv)
        rescue = [string]$bv.rescue
        honest = 'Der letzte Druck im BIOS bleibt bewusst bei dir: VELOX flasht nie selbst. Es holt, prüft und bereitet vor – das Flashen macht das Werkzeug deines Herstellers.'
        sourceConfirmed = [bool](Get-VxProp $board 'verified' $false)
        suspendReboots = [int](Get-VxProp $bf.usb 'flashSuspendReboots' 3)
        canPrepare = (Test-VxBiosChecksPass $Checks)
    }
    return $flash
}

# ------------------------------------------------------------------ job: bios-file-fetch

# Read the stored offer again and make sure it still belongs to this PC (same checks as the stick step).
function Get-VxBiosCheckedOffer([string]$Token, $Id, $Udata) {
    $f = Get-VxBiosUpdateOfferFile
    if (-not [IO.File]::Exists($f)) { throw 'Es liegt kein geprüftes Angebot vor. Prüfe zuerst auf ein BIOS-Update.' }
    $offer = Read-VxJsonFile $f
    if (-not $Token -or $Token -ne [string]$offer.token) { throw 'Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.' }
    $ageH = ((Get-Date) - [datetime]::Parse([string]$offer.checkedAt, [Globalization.CultureInfo]::InvariantCulture)).TotalHours
    if ($ageH -gt [double]$Udata.checks.offerMaxAgeHours -or $ageH -lt -1) { throw 'Das Angebot ist älter als ein Tag. Prüfe noch einmal auf ein BIOS-Update.' }
    if ([string]$Id.vendor -ne [string]$offer.vendor -or [string]$Id.biosVersion -ne [string]$offer.identity.biosVersion) { throw 'Der PC oder die BIOS-Version hat sich seit der Prüfung geändert. Prüfe noch einmal.' }
    return $offer
}

# The order on a real PC: 1. VELOX downloads the file itself, honestly (identifies as "VELOX", only the vendor's download host,
# checksum when the vendor publishes one). 2. Only when the vendor says no, the hand-off: the exact BIOS page of this board opens
# in the normal browser, the user clicks Download once, bios-download-poll notices the file. No faked browser, no hidden browser.
# params { token } -> { ok; path; name; version; hashChecked } | { ok = $false; refused; message; handoff = { url; vendorName; text } }
function Invoke-VxBiosFileFetchJob($Params) {
    $udata = Get-VxBiosUpdateData
    $bf = Get-VxBoardFlashData
    $bdata = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $bdata
    $id = Get-VxBiosUpdateIdentity $raw $facts
    $v = [string]$id.vendor
    if (-not (Test-VxBoardVendor $v)) { throw 'Dieser Weg gilt nur für Mainboards von ASUS, MSI, Gigabyte und ASRock.' }
    $bv = Get-VxProp $bf.vendors $v
    $offer = Get-VxBiosCheckedOffer ([string](Get-VxProp $Params 'token' '')) $id $udata
    $offerFull = [ordered]@{ latest = $offer.latest; extra = $offer.extra }
    $handoff = [ordered]@{
        url = (Get-VxBoardBiosPageUrl $id $bv); vendorName = [string]$bv.name
        text = ('Klick auf der ' + [string]$bv.name + '-Seite einmal auf Download – den Rest macht VELOX.')
    }
    # already fetched earlier (same file, checksum still fine)? then nothing to download
    $own = Get-VxBiosFilesDir
    $name = [string]$offer.latest.fileName
    $have = @(Get-VxBoardDownloadsCandidates $id $v | Where-Object { [string]$_.origin -eq 'velox' -and [string]$_.name -eq $name -and [bool]$_.fits })
    if ($have.Count -gt 0) {
        Set-VxProgress 1 'Schon da'
        return [ordered]@{ ok = $true; path = [string]$have[0].path; name = $name; version = [string]$have[0].version; hashChecked = [bool]$have[0].hashChecked; reused = $true; handoff = $handoff }
    }
    $dir = Get-VxBiosUpdateWorkDir
    if (-not [IO.Directory]::Exists($dir)) { [void][IO.Directory]::CreateDirectory($dir) }
    Set-VxProgress 0.1 ('Lade die BIOS-Datei von ' + [string]$bv.name + ' ...')
    $pkg = $null
    try {
        try { $pkg = Get-VxBoardPackage $offerFull $bv $dir }
        catch {
            $msg = [string]$_.Exception.Message
            if ($msg -eq 'VX_CANCELLED') { throw }
            # a checksum that does not match is not a "refusal" - the file is wrong, so no hand-off to the same file
            $bad = ($msg -match 'Prüfsumme')
            Write-VxLog 'warn' ('BIOS-Datei: ' + $msg)
            Set-VxProgress 1 'Nicht geladen'
            return [ordered]@{
                ok = $false; refused = (-not $bad); badChecksum = $bad
                message = $(if ($bad) { $msg } else { ('Die Seite von ' + [string]$bv.name + ' lässt VELOX die Datei gerade nicht selbst laden. Das ist kein Fehler an deinem PC.') })
                handoff = $handoff
            }
        }
        $fit = Test-VxBoardFileFit $v $id $offer.latest $pkg.files
        if (-not $fit.ok) { throw ('Die geladene Datei passt nicht zu deinem Board: ' + [string]$fit.reason + ' Sie wird nicht benutzt.') }
        if (-not [IO.Directory]::Exists($own)) { [void][IO.Directory]::CreateDirectory($own) }
        $dest = [IO.Path]::Combine($own, $name)
        if ([IO.File]::Exists($dest)) { [IO.File]::Delete($dest) }
        [IO.File]::Copy([string]$pkg.zipPath, $dest)
        $meta = [ordered]@{ boardKey = [string]$id.key; model = [string]$id.model; vendor = $v; version = [string]$offer.latest.version; hashChecked = [bool]$pkg.hashChecked; sha256 = (Get-VxBiosHashHex $dest 'sha256'); url = [string]$offer.latest.url; fetchedAt = (Get-VxNowIso) }
        [IO.File]::WriteAllText($dest + '.velox.json', ($meta | ConvertTo-Json -Depth 30 -Compress), (New-Object System.Text.UTF8Encoding($false)))
        Write-VxLog 'ok' ('BIOS-Datei geladen und geprüft: ' + $name + $(if ([bool]$pkg.hashChecked) { ' (Prüfsumme des Herstellers stimmt)' } else { '' }) + '.')
        Set-VxProgress 1 'Fertig'
        return [ordered]@{ ok = $true; path = $dest; name = $name; version = [string]$offer.latest.version; hashChecked = [bool]$pkg.hashChecked; reused = $false; handoff = $handoff }
    } finally {
        try { if ($null -ne $pkg -and [IO.Directory]::Exists([string]$pkg.dir)) { [IO.Directory]::Delete([string]$pkg.dir, $true) } } catch { $null = $_ }
        try { if ($null -ne $pkg -and [IO.File]::Exists([string]$pkg.zipPath)) { [IO.File]::Delete([string]$pkg.zipPath) } } catch { $null = $_ }
    }
}

# ------------------------------------------------------------------ job: bios-download-poll

# Local only (no network): is there a fitting BIOS file yet - fetched by VELOX or downloaded in the browser? The UI asks every few seconds while it waits.
function Invoke-VxBiosDownloadPollJob($Params) {
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $id = Get-VxBiosUpdateIdentity $raw $facts
    $v = [string]$id.vendor
    if (-not (Test-VxBoardVendor $v)) { return [ordered]@{ ok = $false; found = $false; candidates = @(); best = $null; message = 'Nur für Mainboards von ASUS, MSI, Gigabyte und ASRock.' } }
    $c = @(Get-VxBoardDownloadsCandidates $id $v)
    # is the file newer than the BIOS of this PC? ($null = cannot tell) - a file that is not newer is not flashed "by the way"
    $c = @($c | ForEach-Object {
            $x = $_
            $newer = $null
            if ([string]$x.version) { try { $cmp = Compare-VxBoardVersion ([string]$x.version) ([string]$facts.bios.version); if ($null -ne $cmp) { $newer = ([int]$cmp -gt 0) } } catch { $newer = $null } }
            $x['newer'] = $newer
            $x
        })
    # the candidates come best first (fits, newest version); a file that is known to be older than the BIOS is never "the one"
    $fit = @($c | Where-Object { [bool]$_.fits -and $_.newer -ne $false })
    $best = $null
    if ($fit.Count -gt 0) { $best = $fit[0] }
    return [ordered]@{ ok = $true; found = ($null -ne $best); candidates = $c; best = $best; vendor = $v; polledAt = (Get-VxNowIso) }
}

# ------------------------------------------------------------------ job: bios-usb-prepare

# params { confirm, acknowledged, drive, serial, source: official|downloads, target: bios|flashback, token?, downloadPath? }
function Invoke-VxBiosUsbPrepareJob($Params) {
    $ctx = $global:VxCtx
    if (-not [bool](Get-VxProp $Params 'confirm' $false) -or -not [bool](Get-VxProp $Params 'acknowledged' $false)) { throw 'Bitte bestätige ausdrücklich, dass der Stick gelöscht werden darf.' }
    $drive = ([string](Get-VxProp $Params 'drive' '')).ToUpperInvariant()
    $serial = [string](Get-VxProp $Params 'serial' '')
    $source = [string](Get-VxProp $Params 'source' 'official')
    $target = [string](Get-VxProp $Params 'target' 'bios')
    if (@('official', 'downloads') -notcontains $source) { throw 'Unbekannte Quelle.' }
    if (@('bios', 'flashback') -notcontains $target) { throw 'Unbekanntes Ziel.' }
    if ($drive -notmatch '^[A-Z]:$') { throw 'Wähle zuerst einen Stick.' }
    $udata = Get-VxBiosUpdateData
    $bf = Get-VxBoardFlashData
    Set-VxProgress 0.03 'Prüfe noch einmal alles ...'
    $bdata = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $bdata
    $id = Get-VxBiosUpdateIdentity $raw $facts
    $v = [string]$id.vendor
    if (-not (Test-VxBoardVendor $v)) { throw 'Dieser Weg gilt nur für Mainboards von ASUS, MSI, Gigabyte und ASRock.' }
    $bv = Get-VxProp $bf.vendors $v
    $vd = Get-VxProp $udata.vendors $v
    # --- the safety checks (power, game, windows) - same as every other BIOS update
    $env0 = Get-VxBiosUpdateEnv $facts
    $checks = @(Get-VxBiosUpdateChecks $env0 $vd $udata -FlashInBios)
    if (-not (Test-VxBiosChecksPass $checks)) {
        Write-VxLog 'warn' 'BIOS-Stick: nicht vorbereitet – eine Sicherheitsprüfung ist nicht bestanden.'
        Set-VxProgress 1 'Nicht gestartet'
        return [ordered]@{ ok = $false; blocked = $true; checks = $checks; blockers = @($checks | Where-Object { $_.state -eq 'fail' } | ForEach-Object { [string]$_.detail }); message = 'Der Stick wurde nicht vorbereitet, weil eine Sicherheitsprüfung nicht bestanden ist.' }
    }
    # --- the stick: re-read, must still be the one the user saw
    $d = @(Get-VxBiosUsbDrives | Where-Object { $_.letter -eq $drive })
    if ($d.Count -eq 0) { throw 'Dieses Laufwerk ist kein USB-Stick, den VELOX benutzen darf (oder es ist nicht mehr da). Es wurde nichts gelöscht.' }
    if (-not [bool]$d[0].eligible) { throw ([string]$d[0].reason + ' Es wurde nichts gelöscht.') }
    if (-not $serial -or [string]$d[0].serial -ne $serial) { throw 'Der Stick hat sich seit deiner Auswahl geändert. Wähle ihn noch einmal aus – es wurde nichts gelöscht.' }
    # --- the file: official download (token) or the one the user downloaded (Download folder)
    $dir = Get-VxBiosUpdateWorkDir
    $pkg = $null
    $offerLatest = $null
    $expected = ''
    $fitFile = $null
    $offerFull = $null
    if ($source -eq 'official') {
        $f = Get-VxBiosUpdateOfferFile
        if (-not [IO.File]::Exists($f)) { throw 'Es liegt kein geprüftes Angebot vor. Prüfe zuerst auf ein BIOS-Update.' }
        $offer = Read-VxJsonFile $f
        $token = [string](Get-VxProp $Params 'token' '')
        if (-not $token -or $token -ne [string]$offer.token) { throw 'Die Bestätigung gehört nicht zu diesem Angebot. Prüfe noch einmal auf ein BIOS-Update.' }
        $ageH = ((Get-Date) - [datetime]::Parse([string]$offer.checkedAt, [Globalization.CultureInfo]::InvariantCulture)).TotalHours
        if ($ageH -gt [double]$udata.checks.offerMaxAgeHours -or $ageH -lt -1) { throw 'Das Angebot ist älter als ein Tag. Prüfe noch einmal auf ein BIOS-Update.' }
        if ([string]$id.vendor -ne [string]$offer.vendor -or [string]$id.biosVersion -ne [string]$offer.identity.biosVersion) { throw 'Der PC oder die BIOS-Version hat sich seit der Prüfung geändert. Prüfe noch einmal.' }
        $offerFull = [ordered]@{ latest = $offer.latest; extra = $offer.extra }
        $offerLatest = $offer.latest
        $expected = [string]$offer.latest.version
        Set-VxProgress 0.1 'Lade die BIOS-Datei vom Hersteller ...'
        $pkg = Get-VxBoardPackage $offerFull $bv $dir
    } else {
        $p = [string](Get-VxProp $Params 'downloadPath' '')
        $cands = @(Get-VxBoardDownloadsCandidates $id $v | Where-Object { [string]$_.path -eq $p })
        if ($cands.Count -eq 0) { throw 'Diese Datei liegt nicht im Download-Ordner (oder im BIOS-Ordner von VELOX) oder gehört nicht zu deinem Board.' }
        if (-not [bool]$cands[0].fits) { throw ([string]$cands[0].reason + ' Es wurde nichts gelöscht.') }
        $name = [string]$cands[0].name
        $offerLatest = [ordered]@{ fileName = $name; version = [string]$cands[0].version; hash = ''; hashAlgo = ''; url = '' }
        # a file VELOX fetched itself belongs to the stored offer: its description still knows the Flashback name (ASUS)
        if ([string]$cands[0].origin -eq 'velox') {
            try { $of0 = Get-VxBiosUpdateOfferFile; if ([IO.File]::Exists($of0)) { $o0 = Read-VxJsonFile $of0; if ([string]$o0.latest.fileName -eq $name -and [string]$o0.vendor -eq $v) { $offerFull = [ordered]@{ latest = $o0.latest; extra = $o0.extra } } } } catch { $offerFull = $null }
        }
        $expected = [string]$cands[0].version
        Set-VxProgress 0.3 'Entpacke die BIOS-Datei ...'
        $xdir = [IO.Path]::Combine($dir, 'board-' + [IO.Path]::GetFileNameWithoutExtension($name))
        $files = @(Expand-VxBoardZip $p $xdir)
        $pkg = [ordered]@{ zipPath = $p; dir = $xdir; files = $files; hashChecked = [bool](Get-VxProp $cands[0] 'hashChecked' $false); bytes = [int64](Get-Item -LiteralPath $p).Length }
    }
    try {
        $fit = Test-VxBoardFileFit $v $id $offerLatest $pkg.files
        if (-not $fit.ok) { throw ('Die Datei passt nicht zu deinem Board: ' + [string]$fit.reason + ' Es wurde nichts gelöscht.') }
        $fitFile = $fit.file
        # --- which name goes on the stick
        $nameOnStick = [string]$fitFile.name
        if ($target -eq 'flashback') {
            $fb = ''
            if ($null -ne $offerFull) { $fb = Get-VxBoardFlashbackName $v $bf $offerFull }
            else { $fl0 = Get-VxProp $bv 'flashback'; if ($null -ne $fl0 -and [string]$fl0.rename -eq 'fixed') { $fb = [string]$fl0.fixedName } }
            if (-not $fb) { throw 'Für den Flashback-Knopf kennt VELOX den Dateinamen bei deinem Board nicht sicher (bei ASUS steht er in der Beschreibung der Datei). Nimm „EZ Flash“ im BIOS oder benenne die Datei mit dem Werkzeug „BIOSRenamer“ von ASUS um.' }
            $nameOnStick = $fb
        }
        $srcHash = Get-VxBiosHashHex ([string]$fitFile.path) 'sha256'
        # --- BitLocker (before anything on the stick changes; it resumes by itself)
        $paused = $false
        if ([string]$facts.bitlocker.state -eq 'on') {
            $n = [int](Get-VxProp $bf.usb 'flashSuspendReboots' 3)
            Set-VxProgress 0.6 ('Pausiere BitLocker für die nächsten ' + $n + ' Neustarts ...')
            if ($ctx.Simulate) { $sim0 = Get-VxBiosSimAuto; if ($null -ne $sim0) { [void]$sim0.calls.Add('suspend-bitlocker ' + $n) }; $paused = $true }
            else {
                $okb = $false
                try { $okb = Suspend-VxBitLockerFor $n } catch { $okb = $false }
                if (-not $okb) { throw 'BitLocker konnte nicht pausiert werden – der Stick wurde nicht angetastet. Halte deinen Wiederherstellungsschlüssel bereit (aka.ms/myrecoverykey) oder pausiere BitLocker selbst und versuche es noch einmal.' }
                $paused = $true
            }
            Write-VxLog 'ok' ('BitLocker ist für die nächsten ' + $n + ' Neustarts pausiert und schaltet sich danach von selbst wieder ein.')
        }
        # --- format + copy (the only moment the stick changes)
        Set-VxProgress 0.7 ('Formatiere ' + $drive + ' (' + [string]$d[0].sizeText + ') als FAT32 ...')
        Write-VxLog 'info' ('BIOS-Stick: formatiere ' + $drive + ' (' + [string]$d[0].label + ', ' + [string]$d[0].sizeText + ') und lege ' + $nameOnStick + ' darauf.')
        Format-VxBiosStick $drive ([string](Get-VxProp $bf.usb 'volumeLabel' 'VELOX-BIOS'))
        Set-VxProgress 0.85 'Kopiere die BIOS-Datei auf den Stick ...'
        $destPath = Copy-VxBiosFileToStick ([string]$fitFile.path) $drive $nameOnStick $srcHash
        $ledger = Read-VxBiosLedger
        $ledger['update'] = [ordered]@{ method = 'usb-stick'; vendor = $v; title = ([string]$id.vendorName + ' ' + [string]$id.model); fromVersion = [string]$id.biosVersion; expectedVersion = $expected; startedAt = (Get-VxNowIso); bootAtStart = [string](Get-VxBiosBootTimeIso); status = 'pending'; resultText = '' }
        Save-VxBiosLedger $ledger
        Write-VxLog 'ok' ('BIOS-Stick fertig: ' + $nameOnStick + ' liegt auf ' + $drive + '. Als Nächstes: Neustart ins BIOS und dort „' + [string]$bv.biosFlash.name + '“.')
        Set-VxProgress 1 'Fertig'
        $how = if ($target -eq 'flashback') { Get-VxProp $bv 'flashback' } else { $null }
        return [ordered]@{
            ok = $true; blocked = $false; drive = $drive; fileOnStick = $nameOnStick; target = $target; source = $source; bytes = [int64]$fitFile.size
            checksumChecked = [bool]$pkg.hashChecked; bitlockerPaused = $paused; fromVersion = [string]$id.biosVersion; expectedVersion = $expected
            biosFlash = [ordered]@{ name = [string]$bv.biosFlash.name; biosKey = [string]$bv.biosFlash.biosKey; steps = @($bv.biosFlash.keys | ForEach-Object { [string]$_ }) }
            flashback = $(if ($null -ne $how) { [ordered]@{ name = [string]$how.name; steps = @($how.steps | ForEach-Object { [string]$_ }) } } else { $null })
            message = ('Der Stick ' + $drive + ' ist fertig: „' + $nameOnStick + '“ liegt darauf. Nächster Schritt: Neustart ins BIOS – dort ' + $(if ($target -eq 'flashback') { 'den Flashback-Knopf benutzen' } else { '„' + [string]$bv.biosFlash.name + '“ öffnen und die Datei wählen' }) + '. Den Stick bis dahin stecken lassen.')
        }
    } finally {
        try { if ($null -ne $pkg -and [IO.Directory]::Exists([string]$pkg.dir)) { [IO.Directory]::Delete([string]$pkg.dir, $true) } } catch { $null = $_ }
        try { if ($source -eq 'official' -and $null -ne $pkg -and [IO.File]::Exists([string]$pkg.zipPath)) { [IO.File]::Delete([string]$pkg.zipPath) } } catch { $null = $_ }
    }
}

# The one place that formats. $Drive "E:" has been checked against the removable-drive list a moment ago.
function Format-VxBiosStick([string]$Drive, [string]$Label) {
    if ($Drive -notmatch '^[A-Z]:$') { throw 'Ungültiges Laufwerk.' }
    if ((Test-VxBiosFlashSimulated)) {
        $bs = Get-VxBiosSimBoard
        $sim = Get-VxBiosSimAuto
        if ($null -ne $bs -and [bool](Get-VxProp $bs 'formatFails' $false)) { throw 'Der Stick ließ sich nicht formatieren (Testmodus).' }
        if ($null -ne $sim) { [void]$sim.calls.Add('format ' + $Drive + ' FAT32') }
        $dd = @(@($bs.drives) | Where-Object { [string]$_.letter -eq $Drive })
        if ($dd.Count -gt 0) { $dd[0]['files'] = @(); $dd[0]['fs'] = 'FAT32' }
        return
    }
    $letter = $Drive.Substring(0, 1)
    try {
        $null = Format-Volume -DriveLetter $letter -FileSystem FAT32 -NewFileSystemLabel $Label -Confirm:$false -Force -ErrorAction Stop
        $vol = Get-Volume -DriveLetter $letter -ErrorAction Stop
        if ([string]$vol.FileSystem -ne 'FAT32') { throw 'Der Stick wurde nicht als FAT32 formatiert.' }
    } catch {
        throw ('Der Stick ' + $Drive + ' ließ sich nicht formatieren (' + $_.Exception.Message + '). Es wurde nichts auf den PC geschrieben und nichts geflasht. Ziehe den Stick ab, stecke ihn neu an oder nimm einen anderen.')
    }
}

# Copies the BIOS file to the stick under $Name and checks the copy byte for byte (SHA-256). -> the path on the stick
function Copy-VxBiosFileToStick([string]$Source, [string]$Drive, [string]$Name, [string]$SrcHash) {
    if ($Name -ne [IO.Path]::GetFileName($Name) -or $Name -match '[\\/:]') { throw 'Der Dateiname für den Stick ist nicht in Ordnung.' }
    if (Test-VxBiosFlashSimulated) {
        $bs = Get-VxBiosSimBoard
        $sim = Get-VxBiosSimAuto
        if ($null -ne $sim) { [void]$sim.calls.Add('copy ' + $Name + ' -> ' + $Drive) }
        $dd = @(@($bs.drives) | Where-Object { [string]$_.letter -eq $Drive })
        if ($dd.Count -gt 0) { $dd[0]['files'] = @(@($dd[0]['files']) + $Name) }
        return ($Drive + '\' + $Name)
    }
    $dest = [IO.Path]::Combine($Drive + '\', $Name)
    [IO.File]::Copy($Source, $dest, $true)
    $have = Get-VxBiosHashHex $dest 'sha256'
    if ($have -ne $SrcHash) { throw 'Die Datei auf dem Stick stimmt nicht mit der Original-Datei überein. Ziehe den Stick nicht ab und versuche es noch einmal – oder nimm einen anderen Stick.' }
    try { Write-VolumeCache -DriveLetter $Drive.Substring(0, 1) -ErrorAction Stop } catch { $null = $_ }
    return $dest
}
