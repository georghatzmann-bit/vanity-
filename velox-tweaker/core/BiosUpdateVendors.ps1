# VELOX - core/BiosUpdateVendors.ps1
# BIOS-Update, Teil 1: woher kommt die neueste Version? NUR aus offiziellen Quellen des Herstellers:
#   Dell     downloads.dell.com/catalog/CatalogPC.cab (derselbe Katalog wie Dell Command | Update; MD5 + Authenticode)
#   HP       ftp.hp.com/pub/pcbios/<Plattform>/<Plattform>.xml (derselbe Feed wie die HP Client Management Script Library;
#            MD5 + SHA-384 je Version)
#   Lenovo   download.lenovo.com/catalog/<Typ>_Win<OS>.xml (Katalog von Lenovo Thin Installer / Update Retriever; SHA-256
#            des Paket-XML, das Paket-XML ist selbst XML-signiert und nennt SHA-256 des Installers)
#   Windows Update  Firmware-/UEFI-Kapsel (BiosUpdate.ps1)
# Alles andere (ASUS / MSI / Gigabyte / ASRock-Mainboards): keine dokumentierte Schnittstelle -> keine Versionsabfrage.
#
# Dieses Modul enthaelt die Parser (rein, mit echten Beispieldateien getestet), den Download mit Pruefsumme und
# Host-Liste und die Vergleiche. Es schreibt nichts ins BIOS und startet nichts.
# Nur Funktionsdefinitionen.

function Get-VxBiosUpdateData {
    $ctx = $global:VxCtx
    if ($ctx.Cache.ContainsKey('biosUpdateData')) { return $ctx.Cache['biosUpdateData'] }
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.DataDir, 'bios'), 'update-sources.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'bios'), 'update-sources.json') }
    if (-not [IO.File]::Exists($f)) { throw 'Die BIOS-Update-Quellen (data\bios\update-sources.json) fehlen.' }
    $d = Read-VxJsonFile $f
    $ctx.Cache['biosUpdateData'] = $d
    return $d
}

# ------------------------------------------------------------------ versions

# The numbers a BIOS version text carries: "N32ET90W (1.64 )" -> 1,64 ; "V70 Ver. 01.10.00" -> 1,10,0 ;
# "1.26.1" -> 1,26,1 ; "2803" -> 2803 ; "A12" -> 12. $null when there is none.
function Get-VxBiosVersionKey([string]$Text) {
    $t = ([string]$Text).Trim()
    if (-not $t) { return $null }
    $m = [regex]::Match($t, '\((\d+(?:\.\d+)+)\s*\)')           # Lenovo: N32ET90W (1.64 )
    if (-not $m.Success) { $m = [regex]::Match($t, '(\d+(?:\.\d+)+)') }
    if (-not $m.Success) { $m = [regex]::Match($t, '(\d+)') }
    if (-not $m.Success) { return $null }
    $parts = @()
    foreach ($p in ($m.Groups[1].Value -split '\.')) { $parts += [int64]$p }
    return $parts
}

# -1 (a older), 0, 1 (a newer); $null when one has no number.
function Compare-VxBiosVersion([string]$A, [string]$B) {
    $ka = Get-VxBiosVersionKey $A
    $kb = Get-VxBiosVersionKey $B
    if ($null -eq $ka -or $null -eq $kb) { return $null }
    $n = [math]::Max(@($ka).Count, @($kb).Count)
    for ($i = 0; $i -lt $n; $i++) {
        $x = 0; $y = 0
        if ($i -lt @($ka).Count) { $x = [int64]$ka[$i] }
        if ($i -lt @($kb).Count) { $y = [int64]$kb[$i] }
        if ($x -lt $y) { return -1 }
        if ($x -gt $y) { return 1 }
    }
    return 0
}

# ------------------------------------------------------------------ official download of small text files

# Which fixture document answers a URL in the Testmodus ($VxCtx.Sim.biosAuto.update.docs).
function Get-VxBiosSimDocPath([string]$Url) {
    $sim = Get-VxBiosSimAuto
    if ($null -eq $sim -or -not $sim.ContainsKey('update') -or $null -eq $sim.update) { throw 'Keine Verbindung (Testmodus ohne Update-Daten).' }
    $docs = $sim.update.docs
    $key = $null
    if ($Url -match '^https://ftp\.hp\.com/pub/pcbios/[^/]+/[^/]+\.xml$') { $key = 'hpFeed' }
    elseif ($Url -match '^https://download\.lenovo\.com/catalog/[^/]+\.xml$') { $key = 'lenovoCatalog' }
    elseif ($Url -match '^https://download\.lenovo\.com/pccbbs/mobiles/[^/]+\.xml$') { $key = 'lenovoPackage' }
    elseif ($Url -match '^https://download\.lenovo\.com/pccbbs/mobiles/[^/]+\.html$') { $key = 'lenovoReadme' }
    elseif ($Url -match '^https://www\.asus\.com/support/webapi/ProductV2/GetPDBIOS\?') { $key = 'asusList' }
    elseif ($Url -match '^https://www\.msi\.com/api/v1/product/support/panel\?') { $key = 'msiPanel' }
    elseif ($Url -match '^https://www\.gigabyte\.com/Motherboard/[^/]+/support') { $key = 'gigabytePage' }
    elseif ($Url -match '^https://www\.asrock\.com/MB/') { $key = 'asrockPage' }
    if ($null -eq $key -or -not $docs.ContainsKey($key)) { throw ('Keine Verbindung zu ' + $Url + ' (Testmodus).') }
    if ([string]$docs[$key] -eq '!blocked') { throw 'Der Server des Herstellers antwortet mit 403 Forbidden (Testmodus).' }
    $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.AppRoot, 'tests'), 'fixtures'), 'biosupdate')
    return [IO.Path]::Combine($f, [string]$docs[$key])
}

# HTTPS GET of a small file, only from the vendor's own hosts, size-capped, with a timeout. Bytes, because
# the catalogs of some vendors carry the checksum of the exact bytes (BOM included).
function Get-VxBiosOfficialBytes([string]$Url, [string[]]$Hosts, [int]$MaxBytes = 4194304, [int]$TimeoutSec = 30) {
    $ctx = $global:VxCtx
    $u = $null
    try { $u = [uri]$Url } catch { throw 'Ungültige Adresse.' }
    if ($u.Scheme -ne 'https') { throw 'Nur HTTPS-Adressen sind erlaubt.' }
    if (@($Hosts | Where-Object { [string]::Equals([string]$_, $u.Host, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { throw ('Die Adresse ' + $u.Host + ' gehört nicht zu den offiziellen Quellen des Herstellers.') }
    if ($ctx.Simulate -or -not $ctx.Windows) { return [IO.File]::ReadAllBytes((Get-VxBiosSimDocPath $Url)) }
    $req = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create($Url)
    $req.Timeout = $TimeoutSec * 1000
    $req.ReadWriteTimeout = $TimeoutSec * 1000
    $req.UserAgent = 'VELOX'
    $req.AllowAutoRedirect = $true
    $req.MaximumAutomaticRedirections = 3
    $resp = $req.GetResponse()
    try {
        # a redirect must not leave the vendor's hosts
        if (@($Hosts | Where-Object { [string]::Equals([string]$_, $resp.ResponseUri.Host, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { throw 'Die Antwort kam von einer fremden Adresse.' }
        if ($resp.ContentLength -gt $MaxBytes) { throw 'Die Datei ist größer als erwartet.' }
        $ms = New-Object System.IO.MemoryStream
        $in = $resp.GetResponseStream()
        $buf = New-Object byte[] 65536
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $ms.Write($buf, 0, $n)
            if ($ms.Length -gt $MaxBytes) { throw 'Die Datei ist größer als erwartet.' }
            Test-VxCancel
        }
        return $ms.ToArray()
    } finally { $resp.Close() }
}

function ConvertFrom-VxBiosBytes([byte[]]$Bytes) {
    return [Text.Encoding]::UTF8.GetString($Bytes).TrimStart([char]0xFEFF)
}

function Get-VxBiosOfficialText([string]$Url, [string[]]$Hosts, [int]$MaxBytes = 4194304, [int]$TimeoutSec = 30) {
    return (ConvertFrom-VxBiosBytes (Get-VxBiosOfficialBytes $Url $Hosts $MaxBytes $TimeoutSec))
}

# ------------------------------------------------------------------ keywords -> plain German (the vendor's own text stays next to it)

function Get-VxBiosPlainHints([string[]]$Lines) {
    $text = (@($Lines) -join ' ')
    $rules = @(
        @{ rx = '(?i)security|vulnerab|\bCVE-|\bDSA\b|advisor'; text = 'Enthält Sicherheits-Korrekturen.' },
        @{ rx = '(?i)microcode|\bucode\b'; text = 'Neuer CPU-Microcode (Stabilität und Sicherheit des Prozessors).' },
        @{ rx = '(?i)AGESA|memory (compat|training|stab)|\bDDR[345]\b|\bRAM\b|\bXMP\b|\bEXPO\b'; text = 'Betrifft den Arbeitsspeicher (Kompatibilität oder Stabilität).' },
        @{ rx = '(?i)secure ?boot|\bTPM\b|\bfTPM\b'; text = 'Betrifft Secure Boot oder TPM.' },
        @{ rx = '(?i)\bfix(ed|es)?\b|problem|issue|resolv|stabil'; text = 'Behebt Fehler.' },
        @{ rx = '(?i)\bimprov|enhanc|new function|support for|added|update(d)? the'; text = 'Bringt Verbesserungen oder neue Funktionen.' },
        @{ rx = '(?i)resizable ?bar|above 4g|PCIe|NVMe|USB|thunderbolt'; text = 'Betrifft Anschlüsse oder Grafikkarte (PCIe / USB / NVMe).' },
        @{ rx = '(?i)fan|thermal|cooling|temperature'; text = 'Betrifft Lüfter oder Temperaturen.' }
    )
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($r in $rules) { if ([regex]::IsMatch($text, [string]$r.rx)) { $out.Add([string]$r.text) } }
    if ($out.Count -eq 0 -and $text.Trim()) { $out.Add('Der Hersteller beschreibt das Update nur auf Englisch – der Originaltext steht darunter.') }
    return $out.ToArray()
}

# ------------------------------------------------------------------ HP

# https://ftp.hp.com/pub/pcbios/<ID>/<ID>.xml -> @{ sysId; releases: [ { version; date; bin; critical; rollback; md5; sha384 } ] newest first }
function ConvertFrom-VxHpBiosFeed([string]$Xml) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.LoadXml($Xml.TrimStart([char]0xFEFF))
    if ($null -eq $doc.SelectSingleNode('/BIOS')) { throw 'Der HP-Feed ist unbekannt aufgebaut.' }
    $rel = New-Object System.Collections.ArrayList
    foreach ($n in @($doc.SelectNodes('/BIOS/Rel'))) {
        $bin = [string]$n.GetAttribute('Bin')
        if (-not $bin.ToLowerInvariant().EndsWith('.bin')) { continue }      # the library ignores archives, so do we
        [void]$rel.Add([ordered]@{
                version = ([string]$n.GetAttribute('Ver')).TrimStart('0'); versionRaw = [string]$n.GetAttribute('Ver'); date = [string]$n.GetAttribute('Date'); bin = $bin
                critical = (([string]$n.GetAttribute('L')).Trim() -eq '1'); rollback = (([string]$n.GetAttribute('RB')).Trim() -eq '1')
                md5 = ([string]$n.GetAttribute('Md5')).ToLowerInvariant(); sha384 = ([string]$n.GetAttribute('Sha384')).ToLowerInvariant()
            })
    }
    $list = @($rel.ToArray())
    $best = @()
    foreach ($r in $list) {
        $placed = $false
        for ($i = 0; $i -lt $best.Count; $i++) {
            if ((Compare-VxBiosVersion ([string]$r.versionRaw) ([string]$best[$i].versionRaw)) -gt 0) { $best = @($best[0..($i - 1)] | Where-Object { $null -ne $_ }) + @($r) + @($best[$i..($best.Count - 1)]); $placed = $true; break }
        }
        if (-not $placed) { $best = @($best) + @($r) }
    }
    return [ordered]@{ sysId = [string]$doc.SelectSingleNode('/BIOS/SysId').InnerText; releases = $best }
}

# ------------------------------------------------------------------ Lenovo

# Catalog -> BIOS packages [ { location; sha256 } ]
function ConvertFrom-VxLenovoCatalog([string]$Xml) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.LoadXml($Xml.TrimStart([char]0xFEFF))
    $out = @()
    foreach ($n in @($doc.SelectNodes('/packages/package'))) {
        $cat = [string]$n.SelectSingleNode('category').InnerText
        if ($cat -notmatch '(?i)^BIOS') { continue }
        $cs = $n.SelectSingleNode('checksum')
        $out += [ordered]@{ location = ([string]$n.SelectSingleNode('location').InnerText).Trim(); category = $cat; sha256 = $(if ($null -ne $cs) { ([string]$cs.InnerText).Trim().ToLowerInvariant() } else { '' }) }
    }
    return $out
}

# Package XML -> what the update is and how Lenovo itself installs it
function ConvertFrom-VxLenovoPackage([string]$Xml) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.LoadXml($Xml.TrimStart([char]0xFEFF))
    $p = $doc.SelectSingleNode('/Package')
    if ($null -eq $p) { throw 'Das Lenovo-Paket ist unbekannt aufgebaut.' }
    $inst = $doc.SelectSingleNode('/Package/Files/Installer/File')
    $readme = $doc.SelectSingleNode('/Package/Files/Readme/File')
    $cmd = $doc.SelectSingleNode('/Package/Install/Cmdline')
    $ext = $doc.SelectSingleNode('/Package/ExtractCommand')
    $rel = $doc.SelectSingleNode('/Package/ReleaseDate')
    $reb = $doc.SelectSingleNode('/Package/Reboot')
    $levels = @(@($doc.SelectNodes('/Package/Dependencies/And/_Bios/Level')) | ForEach-Object { [string]$_.InnerText })
    $inst2 = @(@($doc.SelectNodes('/Package/DetectInstall/_Bios/Level')) | ForEach-Object { [string]$_.InnerText })
    $title = $doc.SelectSingleNode('/Package/Title/Desc')
    $sev = $doc.SelectSingleNode('/Package/Severity')
    $sig = ($null -ne $doc.SelectSingleNode("//*[local-name()='Signature']"))
    return [ordered]@{
        id = [string]$p.GetAttribute('id'); name = [string]$p.GetAttribute('name'); version = [string]$p.GetAttribute('version')
        title = $(if ($null -ne $title) { [string]$title.InnerText } else { '' }); date = $(if ($null -ne $rel) { [string]$rel.InnerText } else { '' })
        severity = $(if ($null -ne $sev) { [string]$sev.GetAttribute('type') } else { '' })
        installerName = $(if ($null -ne $inst) { [string]$inst.SelectSingleNode('Name').InnerText } else { '' })
        installerSha256 = $(if ($null -ne $inst) { ([string]$inst.SelectSingleNode('CRC').InnerText).Trim().ToLowerInvariant() } else { '' })
        installerSize = $(if ($null -ne $inst) { [int64]$inst.SelectSingleNode('Size').InnerText } else { 0 })
        readmeName = $(if ($null -ne $readme) { [string]$readme.SelectSingleNode('Name').InnerText } else { '' })
        installCmd = $(if ($null -ne $cmd) { ([string]$cmd.InnerText).Trim() } else { '' })
        extractCmd = $(if ($null -ne $ext) { ([string]$ext.InnerText).Trim() } else { '' })
        rebootType = $(if ($null -ne $reb) { [string]$reb.GetAttribute('type') } else { '' })
        requiresLevels = $levels; installedLevels = $inst2; signed = $sig
    }
}

# Lenovo levels are BIOS-string prefixes with a trailing *: "N32ET9*" matches "N32ET90W (1.64 )".
function Test-VxLenovoLevel([string[]]$Levels, [string]$BiosVersion) {
    foreach ($l in @($Levels)) {
        if (-not $l) { continue }
        $rx = '^' + ([regex]::Escape($l.Trim()) -replace '\\\*', '.*')
        if ([regex]::IsMatch(([string]$BiosVersion).Trim(), $rx, 'IgnoreCase')) { return $true }
    }
    return $false
}

# Readme HTML -> the vendor's "Changes in This Release" as lines.
function ConvertFrom-VxLenovoReadme([string]$Html) {
    $i = $Html.IndexOf('Changes in This Release', [StringComparison]::OrdinalIgnoreCase)
    if ($i -lt 0) { return @() }
    $seg = $Html.Substring($i)
    $j = $seg.IndexOf('Dependency', [StringComparison]::OrdinalIgnoreCase)
    if ($j -gt 0) { $seg = $seg.Substring(0, $j) }
    $t = [regex]::Replace($seg, '<[^>]+>', "`n")
    $t = [System.Net.WebUtility]::HtmlDecode($t) -replace [char]0xA0, ' '
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($l in ($t -split "`r?`n")) {
        $x = $l.Trim()
        if (-not $x -or $x -match '^(?i)Changes in This Release$') { continue }
        $lines.Add($x)
    }
    # glue "[Problem fixes]" headings and "- bullet" lines
    return $lines.ToArray()
}

# ------------------------------------------------------------------ Dell

function ConvertTo-VxDellDate([string]$Text) {
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact($Text.Trim(), 'MMMM d, yyyy', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d.ToString('yyyy-MM-dd') }
    return $null
}

function ConvertTo-VxNameKey([string]$Text) { return (([string]$Text).ToLowerInvariant() -replace '[^a-z0-9]', '') }

# Streams CatalogPC.xml (57 MB in real life) once and returns the BIOS packages that fit a system:
# SystemID (4 hex digits, from SMBIOS) or - when the SystemID is unknown - the model name. Newest first.
# Streams CatalogPC.xml (57 MB in real life) once and returns the BIOS packages that fit a system:
# SystemID (4 hex digits, from SMBIOS) or - when the SystemID is unknown - the model name. Newest first.
# Only the ~500 BIOS components are parsed as XML; the other 3500 are skipped by a plain text test.
function Read-VxDellCatalogBios([string]$Path, [string]$SystemId, [string]$ModelName) {
    $set = New-Object System.Xml.XmlReaderSettings
    $set.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $set.XmlResolver = $null
    $mk = ConvertTo-VxNameKey $ModelName
    $found = New-Object System.Collections.ArrayList
    $r = [System.Xml.XmlReader]::Create($Path, $set)
    $n = 0
    try {
        [void]$r.MoveToContent()
        while (-not $r.EOF) {
            if ($r.NodeType -eq [System.Xml.XmlNodeType]::Element -and $r.Name -eq 'SoftwareComponent') {
                $frag = $r.ReadOuterXml()
                $n++
                if (($n % 400) -eq 0) { Test-VxCancel }
                if ($frag.IndexOf('<ComponentType value="BIOS">', [StringComparison]::Ordinal) -lt 0) { continue }
                $doc = New-Object System.Xml.XmlDocument
                $doc.XmlResolver = $null
                $doc.LoadXml($frag)
                $el = $doc.DocumentElement
                $match = $false
                foreach ($m in @($el.SelectNodes('SupportedSystems//Model'))) {
                    $sid = [string]$m.GetAttribute('systemID')
                    if ($SystemId -and [string]::Equals($sid, $SystemId, [StringComparison]::OrdinalIgnoreCase)) { $match = $true; break }
                    if (-not $SystemId -and $mk) {
                        $d = $m.SelectSingleNode('Display')
                        $dn = ''; if ($null -ne $d) { $dn = ConvertTo-VxNameKey ([string]$d.InnerText) }
                        if ($dn -and ($dn.Contains($mk) -or $mk.Contains($dn))) { $match = $true; break }
                    }
                }
                if (-not $match) { continue }
                $crit = $el.SelectSingleNode('Criticality')
                $imp = $el.SelectSingleNode('ImportantInfo')
                $dd = $el.SelectSingleNode('Description/Display')
                $size = [int64]0
                [void][int64]::TryParse([string]$el.GetAttribute('size'), [ref]$size)
                [void]$found.Add([ordered]@{
                        version = [string]$el.GetAttribute('dellVersion'); date = (ConvertTo-VxDellDate ([string]$el.GetAttribute('releaseDate'))); path = [string]$el.GetAttribute('path')
                        md5 = ([string]$el.GetAttribute('hashMD5')).ToLowerInvariant(); size = $size
                        critical = $(if ($null -ne $crit) { ([string]$crit.GetAttribute('value') -eq '2') } else { $false })
                        infoUrl = $(if ($null -ne $imp) { [string]$imp.GetAttribute('URL') } else { '' }); description = $(if ($null -ne $dd) { [string]$dd.InnerText } else { '' }); packageId = [string]$el.GetAttribute('packageID')
                    })
            } else { [void]$r.Read() }
        }
    } finally { $r.Close() }
    $best = @()
    foreach ($c in @($found.ToArray())) {
        $placed = $false
        for ($i = 0; $i -lt $best.Count; $i++) {
            if ((Compare-VxBiosVersion ([string]$c.version) ([string]$best[$i].version)) -gt 0) {
                $head = @(); if ($i -gt 0) { $head = @($best[0..($i - 1)]) }
                $best = $head + @($c) + @($best[$i..($best.Count - 1)]); $placed = $true; break
            }
        }
        if (-not $placed) { $best = @($best) + @($c) }
    }
    return $best
}

# The catalog as an XML file: a fixture in the Testmodus, else CatalogPC.cab -> expand.exe -> cached for 24 h.
function Get-VxDellCatalogXmlPath([string]$CatalogUrl, [string[]]$Hosts) {
    $ctx = $global:VxCtx
    if ($ctx.Simulate -or -not $ctx.Windows) {
        $sim = Get-VxBiosSimAuto
        if ($null -eq $sim -or -not $sim.ContainsKey('update') -or -not $sim.update.docs.ContainsKey('dellCatalog')) { throw 'Keine Verbindung zu downloads.dell.com (Testmodus).' }
        return [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'tests'), 'fixtures'), 'biosupdate'), [string]$sim.update.docs['dellCatalog'])
    }
    $dir = Get-VxDataPath 'bios-update'
    if (-not [IO.Directory]::Exists($dir)) { [void][IO.Directory]::CreateDirectory($dir) }
    $xml = [IO.Path]::Combine($dir, 'CatalogPC.xml')
    if ([IO.File]::Exists($xml) -and ([DateTime]::UtcNow - [IO.File]::GetLastWriteTimeUtc($xml)).TotalHours -lt 24) { return $xml }
    $cab = [IO.Path]::Combine($dir, 'CatalogPC.cab')
    Set-VxProgress 0.25 'Lade den Dell-Katalog (3 MB) ...'
    $null = Save-VxOfficialDownload $CatalogUrl $cab $Hosts '' '' 20971520 'Dell-Katalog'
    Set-VxProgress 0.4 'Entpacke den Dell-Katalog ...'
    $r = Invoke-VxNative -FilePath (Get-VxSystemTool 'expand.exe') -Arguments @($cab, '-F:CatalogPC.xml', $dir) -TimeoutSec 120
    if ($r.ExitCode -ne 0 -or -not [IO.File]::Exists($xml)) { throw 'Der Dell-Katalog ließ sich nicht entpacken.' }
    try { [IO.File]::Delete($cab) } catch { $null = $_ }
    return $xml
}

# ------------------------------------------------------------------ download with checksum

function Get-VxBiosHashHex([string]$Path, [string]$Algo) {
    $h = $null
    switch ($Algo.ToLowerInvariant()) {
        'md5' { $h = [System.Security.Cryptography.MD5]::Create() }
        'sha1' { $h = [System.Security.Cryptography.SHA1]::Create() }
        'sha256' { $h = [System.Security.Cryptography.SHA256]::Create() }
        'sha384' { $h = [System.Security.Cryptography.SHA384]::Create() }
        default { throw ('Unbekanntes Prüfsummen-Verfahren: ' + $Algo) }
    }
    $fs = [IO.File]::OpenRead($Path)
    try { return ([BitConverter]::ToString($h.ComputeHash($fs)).Replace('-', '').ToLowerInvariant()) } finally { $fs.Dispose(); $h.Dispose() }
}

# Downloads $Url to $Dest through a .part file: HTTPS only, only the vendor's hosts (redirects too), size cap,
# progress, cancel, timeout; then compares the checksum (when $Hash is given). Throws a German text on any failure
# and never leaves a half or wrong file behind.
function Save-VxOfficialDownload([string]$Url, [string]$Dest, [string[]]$Hosts, [string]$Algo, [string]$Hash, [long]$MaxBytes, [string]$What, [int]$TimeoutSec = 600) {
    $u = [uri]$Url
    if ($u.Scheme -ne 'https') { throw ($What + ': nur HTTPS-Downloads sind erlaubt.') }
    if (@($Hosts | Where-Object { [string]::Equals([string]$_, $u.Host, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { throw ($What + ': die Adresse gehört nicht zu den offiziellen Quellen des Herstellers.') }
    $part = $Dest + '.part'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $resp = $null; $out = $null; $total = 0L
    try {
        $req = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create($Url)
        $req.Timeout = 30000; $req.ReadWriteTimeout = 30000; $req.UserAgent = 'VELOX'; $req.AllowAutoRedirect = $true; $req.MaximumAutomaticRedirections = 3
        try { $resp = $req.GetResponse() } catch { throw ($What + ' konnte nicht geladen werden: ' + $_.Exception.Message) }
        if (@($Hosts | Where-Object { [string]::Equals([string]$_, $resp.ResponseUri.Host, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { throw ($What + ': die Antwort kam von einer fremden Adresse – abgebrochen.') }
        $len = [long]$resp.ContentLength
        if ($len -gt $MaxBytes) { throw ($What + ': die Datei ist größer als erwartet – abgebrochen.') }
        $in = $resp.GetResponseStream()
        $out = [IO.File]::Open($part, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $buf = New-Object byte[] 65536
        $lastP = 0
        while ($true) {
            Test-VxCancel
            if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) { throw ($What + ': Zeitüberschreitung beim Laden.') }
            $n = $in.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $total += $n
            if ($total -gt $MaxBytes) { throw ($What + ': die Datei ist größer als erwartet – abgebrochen.') }
            $out.Write($buf, 0, $n)
            if ($sw.ElapsedMilliseconds - $lastP -gt 400) {
                $lastP = $sw.ElapsedMilliseconds
                $p = 0.3; if ($len -gt 0) { $p = 0.3 + 0.3 * ($total / $len) }
                Set-VxProgress $p ('{0} wird geladen – {1} von {2}' -f $What, (Format-VxBytes $total), (Format-VxBytes ([math]::Max($len, $total))))
            }
        }
        $out.Dispose(); $out = $null
        if ($Hash) {
            Set-VxProgress 0.62 ('Prüfsumme (' + $Algo.ToUpperInvariant() + ') wird geprüft ...')
            $h = Get-VxBiosHashHex $part $Algo
            if ($h -ne $Hash.ToLowerInvariant()) { throw ($What + ': die Prüfsumme stimmt nicht mit der des Herstellers überein. Die Datei wurde verworfen und nicht gestartet.') }
        }
        if ([IO.File]::Exists($Dest)) { [IO.File]::Delete($Dest) }
        [IO.File]::Move($part, $Dest)
        return [ordered]@{ bytes = $total; ms = [int]$sw.ElapsedMilliseconds }
    } finally {
        if ($null -ne $out) { try { $out.Dispose() } catch { $null = $_ } }
        if ($null -ne $resp) { try { $resp.Close() } catch { $null = $_ } }
        if ([IO.File]::Exists($part)) { try { [IO.File]::Delete($part) } catch { $null = $_ } }
    }
}

# Authenticode signature of a downloaded program: valid AND signed by the vendor ($SignerRx on the certificate subject).
# Returns @{ ok; status; signer }. The Testmodus answers from the fixture.
function Test-VxBiosSignature([string]$Path, [string]$SignerRx) {
    $ctx = $global:VxCtx
    if ($ctx.Simulate -or -not $ctx.Windows) {
        $sim = Get-VxBiosSimAuto
        $s = 'valid'
        if ($null -ne $sim -and $sim.ContainsKey('update') -and $null -ne $sim.update -and $sim.update.download.ContainsKey('signature')) { $s = [string]$sim.update.download.signature }
        return @{ ok = ($s -eq 'valid'); status = $s; signer = 'Testmodus' }
    }
    $sig = Get-AuthenticodeSignature -LiteralPath $Path
    $subj = ''
    if ($null -ne $sig.SignerCertificate) { $subj = [string]$sig.SignerCertificate.Subject }
    $ok = ([string]$sig.Status -eq 'Valid' -and $subj -and [regex]::IsMatch($subj, $SignerRx))
    return @{ ok = $ok; status = [string]$sig.Status; signer = $subj }
}

# ------------------------------------------------------------------ the finder

# Newest official version for this PC. $Identity: Get-VxBiosUpdateIdentity. Never throws for "no connection":
# returns found = $false with a German reason.
# -> @{ source; sourceName; sourceUrl; found; reason; latest = @{ version; date; fileName; url; size; hashAlgo; hash; critical; rollback; infoUrl; installCmd }
#       ; changelogLines[]; changelogUrl; plain[] }
function Find-VxBiosLatest($Identity) {
    $data = Get-VxBiosUpdateData
    $v = [string]$Identity.vendor
    $vd = Get-VxProp $data.vendors $v
    if ($null -eq $vd) { $vd = $data.vendors.generic }
    $o = [ordered]@{ source = [string]$vd.source; sourceName = ''; sourceUrl = ''; found = $false; reason = ''; latest = $null; changelogLines = @(); changelogUrl = ''; plain = @(); extra = $null }
    try {
        switch ([string]$vd.source) {
            'hp-feed' {
                $o.sourceName = 'HP (ftp.hp.com/pub/pcbios)'
                $id = [string]$Identity.hpPlatform
                if (-not $id) { $o.reason = 'Die HP-Plattform-Kennung dieses PCs ließ sich nicht lesen.'; return $o }
                $url = ([string]$vd.feedBase).TrimEnd('/') + '/' + $id + '/' + $id + '.xml'
                $o.sourceUrl = $url
                $feed = ConvertFrom-VxHpBiosFeed (Get-VxBiosOfficialText $url @($vd.hosts))
                if (@($feed.releases).Count -eq 0) { $o.reason = 'HP kennt für diesen PC keine BIOS-Datei im Feed.'; return $o }
                $r = $feed.releases[0]
                $o.found = $true
                $o.latest = [ordered]@{ version = [string]$r.version; date = [string]$r.date; fileName = [string]$r.bin; url = ([string]$vd.feedBase).TrimEnd('/') + '/' + $id + '/' + [string]$r.bin; size = 0; hashAlgo = 'sha384'; hash = [string]$r.sha384; hashMd5 = [string]$r.md5; critical = [bool]$r.critical; rollback = [bool]$r.rollback; infoUrl = [string]$vd.supportUrl; installCmd = '' }
                $o.changelogLines = @()
                $o.changelogUrl = [string]$vd.supportUrl
                if ([bool]$r.critical) { $o.plain = @('HP stuft dieses Update als „kritisch“ ein.') } else { $o.plain = @('HP stuft dieses Update als „empfohlen“ ein.') }
                $o.plain += 'HP veröffentlicht im Feed keine Änderungsliste – die Versionshinweise stehen beim HP Support zu deinem Modell.'
                $o.extra = [ordered]@{ releases = @($feed.releases | Select-Object -First 5) }
            }
            'lenovo-catalog' {
                $o.sourceName = 'Lenovo (download.lenovo.com/catalog)'
                $mtm = [string]$Identity.lenovoMtm
                if (-not $mtm) { $o.reason = 'Der Lenovo-Gerätetyp dieses PCs ließ sich nicht lesen.'; return $o }
                $osList = @([string]$Identity.lenovoOs); if ($osList[0] -eq '11') { $osList += '10' } else { $osList += '11' }
                $cat = $null; $catUrl = ''
                foreach ($os in $osList) {
                    $catUrl = ([string]$vd.catalogUrl).Replace('{mtm}', $mtm).Replace('{os}', $os)
                    try { $cat = @(ConvertFrom-VxLenovoCatalog (Get-VxBiosOfficialText $catUrl @($vd.hosts))); break } catch { $cat = $null }
                }
                $o.sourceUrl = $catUrl
                if ($null -eq $cat) { $o.reason = 'Lenovo hat für diesen Gerätetyp keinen Katalog oder er war nicht erreichbar.'; return $o }
                if ($cat.Count -eq 0) { $o.reason = 'Im Lenovo-Katalog steht für diesen PC kein BIOS-Paket.'; return $o }
                $best = $null; $bestPkg = $null
                foreach ($c in @($cat | Select-Object -First 4)) {
                    $bytes = Get-VxBiosOfficialBytes ([string]$c.location) @($vd.hosts)
                    $have = Get-VxBiosBytesSha256 $bytes
                    if ($c.sha256 -and $have -ne $c.sha256) { continue }          # the package XML must be the one the catalog names
                    $txt = ConvertFrom-VxBiosBytes $bytes
                    $pkg = ConvertFrom-VxLenovoPackage $txt
                    if ($null -eq $best -or (Compare-VxBiosVersion ([string]$pkg.version) ([string]$bestPkg.version)) -gt 0) { $best = $c; $bestPkg = $pkg }
                }
                if ($null -eq $bestPkg) { $o.reason = 'Das Lenovo-Paket passte nicht zur Prüfsumme im Katalog – VELOX bietet es deshalb nicht an.'; return $o }
                $base = ([string]$best.location).Substring(0, ([string]$best.location).LastIndexOf('/') + 1)
                $o.found = $true
                $o.latest = [ordered]@{ version = [string]$bestPkg.version; date = [string]$bestPkg.date; fileName = [string]$bestPkg.installerName; url = $base + [string]$bestPkg.installerName; size = [int64]$bestPkg.installerSize; hashAlgo = 'sha256'; hash = [string]$bestPkg.installerSha256; critical = ([string]$bestPkg.severity -eq '1'); rollback = $true; infoUrl = $base + [string]$bestPkg.readmeName; installCmd = [string]$bestPkg.installCmd }
                $o.extra = [ordered]@{ package = $bestPkg; packageUrl = [string]$best.location }
                $o.changelogUrl = $base + [string]$bestPkg.readmeName
                try { $o.changelogLines = @(ConvertFrom-VxLenovoReadme (Get-VxBiosOfficialText $o.changelogUrl @($vd.hosts) 8388608)) } catch { $o.changelogLines = @() }
                $o.plain = @(Get-VxBiosPlainHints $o.changelogLines)
            }
            'dell-catalog' {
                $o.sourceName = 'Dell (downloads.dell.com, CatalogPC.cab)'
                $o.sourceUrl = [string]$vd.catalogUrl
                if (-not $Identity.dellSystemId -and -not $Identity.model) { $o.reason = 'Weder SystemID noch Modellname dieses PCs ließen sich lesen.'; return $o }
                $xmlPath = Get-VxDellCatalogXmlPath ([string]$vd.catalogUrl) @($vd.hosts)
                Set-VxProgress 0.5 'Suche dein Modell im Dell-Katalog ...'
                $hits = @(Read-VxDellCatalogBios $xmlPath ([string]$Identity.dellSystemId) ([string]$Identity.model))
                if ($hits.Count -eq 0) { $o.reason = 'Im Dell-Katalog steht für dieses Modell kein BIOS-Paket.'; return $o }
                $h = $hits[0]
                $o.found = $true
                $o.latest = [ordered]@{ version = [string]$h.version; date = [string]$h.date; fileName = ([string]$h.path -split '/')[-1]; url = ([string]$vd.downloadBase).TrimEnd('/') + '/' + [string]$h.path; size = [int64]$h.size; hashAlgo = 'md5'; hash = [string]$h.md5; critical = [bool]$h.critical; rollback = $true; infoUrl = [string]$h.infoUrl; installCmd = '' }
                $o.extra = [ordered]@{ packageId = [string]$h.packageId; candidates = @($hits | Select-Object -First 5 | ForEach-Object { [ordered]@{ version = $_.version; date = $_.date } }) }
                $o.changelogUrl = [string]$h.infoUrl
                $o.changelogLines = @([string]$h.description)
                $o.plain = @(Get-VxBiosPlainHints $o.changelogLines)
                if ([bool]$h.critical) { $o.plain = @('Dell stuft dieses Update als „dringend“ ein.') + $o.plain }
            }
            'board-feed' {
                # ASUS / MSI / Gigabyte / ASRock mainboards (core/BiosBoard.ps1)
                $o = Find-VxBoardBiosLatest $Identity $vd (Get-VxBoardFlashData)
            }
            default {
                $o.sourceName = 'Hersteller'
                $o.reason = [string](Get-VxProp $vd 'text' '')
            }
        }
    } catch {
        $o.found = $false
        $o.reason = 'Die Versionsabfrage beim Hersteller hat nicht geklappt: ' + [string]$_.Exception.Message
        Write-VxFileLog 'warn' ('BIOS-Update: ' + $_.Exception.Message)
        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
    }
    return $o
}

function Get-VxBiosBytesSha256([byte[]]$Bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant()) } finally { $sha.Dispose() }
}
