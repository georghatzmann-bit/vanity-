# VELOX - core/BiosBoard.ps1
# BIOS-Update fuer Mainboards (ASUS, MSI, Gigabyte, ASRock), Teil 4: welche Version ist die neueste, und ist die Datei
# wirklich fuer dieses Board? VELOX flasht NIE selbst - dieses Modul findet, laedt (nur vom Hersteller), prueft und
# entpackt; was danach damit passiert (USB-Stick, Hersteller-Werkzeug) steht in BiosFlash.ps1.
#
#   ASUS      https://www.asus.com/support/webapi/ProductV2/GetPDBIOS  - die Schnittstelle, die die ASUS-Support-Seite selbst
#             lädt (JSON, mit SHA-256 je Datei, Download von dlcdnets.asus.com). Echt getestet.
#   MSI / Gigabyte / ASRock   die Support-Seiten liegen hinter einem Bot-Schutz des Herstellers. VELOX liest nur, was
#             die Seite oeffentlich ausliefert (Links auf den Download-Host des Herstellers) und sagt ehrlich
#             "kann ich gerade nicht pruefen", wenn der Hersteller VELOX abweist - nie ein Absturz, nie ein Umgehen.
# Nichts davon ist offiziell dokumentiert: die Parser sind tolerant und scheitern in eine ehrliche Meldung.
# Nur Funktionsdefinitionen.

# ------------------------------------------------------------------ data

function Get-VxBoardFlashData {
    $ctx = $global:VxCtx
    if ($ctx.Cache.ContainsKey('boardFlashData')) { return $ctx.Cache['boardFlashData'] }
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.DataDir, 'bios'), 'board-flash.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'bios'), 'board-flash.json') }
    if (-not [IO.File]::Exists($f)) { throw 'Die Mainboard-Update-Daten (data\bios\board-flash.json) fehlen.' }
    $d = Read-VxJsonFile $f
    $ctx.Cache['boardFlashData'] = $d
    return $d
}

function Test-VxBoardVendor([string]$Vendor) { return (@('asus', 'msi', 'gigabyte', 'asrock') -contains $Vendor) }

# ------------------------------------------------------------------ the board

# lower-case letters and digits only: "ROG STRIX B550-F GAMING (WI-FI)" -> "rogstrixb550fgamingwifi"
function ConvertTo-VxBoardKey([string]$Text) { return (([string]$Text).ToLowerInvariant() -replace '[^a-z0-9]', '') }

# Does the file name key contain the model key as a WHOLE name? "b650mprors" is in "b650mprors320rom" but not in
# "b650mprorswifi320rom" (a different board) - what follows the model must be a version, ASUS, ROM ..., never another word.
function Test-VxBoardKeyIn([string]$FileKey, [string]$ModelKey) {
    if (-not $ModelKey) { return $false }
    $i = $FileKey.IndexOf($ModelKey, [StringComparison]::Ordinal)
    while ($i -ge 0) {
        $rest = $FileKey.Substring($i + $ModelKey.Length)
        if ($rest -eq '' -or $rest -match '^(asus|rom|bios|bin|cap|zip|ms|v?\d|[a-z]\d)') { return $true }
        $i = $FileKey.IndexOf($ModelKey, $i + 1, [StringComparison]::Ordinal)
    }
    return $false
}

# "MAG B650 TOMAHAWK WIFI" -> "MAG-B650-TOMAHAWK-WIFI"
function ConvertTo-VxBoardSlug([string]$Text) { return ((([string]$Text).Trim() -replace '[^A-Za-z0-9]+', '-').Trim('-')) }

# What the board calls itself (Win32_BaseBoard.Product), cleaned: no "(MS-7D75)" tail, but the code kept.
# -> @{ model; modelRaw; key; slug; msCode; platform; revision }
function Get-VxBoardIdentity($Raw, $Facts) {
    $bb = Get-VxProp $Raw 'baseBoard'
    $raw0 = ([string](Get-VxProp $bb 'Product' '')).Trim()
    if (-not $raw0 -or $raw0 -match '(?i)^(base board|default string|to be filled.*|not applicable|system product name)$') { $raw0 = [string]$Facts.board.model }
    $ms = ''
    $m = [regex]::Match($raw0, '(?i)\(\s*MS-([0-9A-Z]{4})\s*\)')
    if ($m.Success) { $ms = $m.Groups[1].Value.ToUpperInvariant() }
    $model = ([regex]::Replace($raw0, '(?i)\s*\(\s*MS-[0-9A-Z]{4}\s*\)', '')).Trim()
    $plat = 'Intel'
    if ([string]$Facts.cpu.vendor -eq 'amd') { $plat = 'AMD' }
    return [ordered]@{
        model = $model; modelRaw = $raw0; key = (ConvertTo-VxBoardKey $model); slug = (ConvertTo-VxBoardSlug $model)
        msCode = $ms; platform = $plat; revision = ([string](Get-VxProp $bb 'Version' '')).Trim()
    }
}

# ------------------------------------------------------------------ versions (letters and digits: "F5d", "1A5", "3646", "3.20")

# The part of a BIOS version text that the vendor counts: "E7D75AMS.1A5" -> "1A5", "7D75vA5" -> "A5", "F5" -> "F5", "P3.20" -> "3.20".
function Get-VxBoardVersionToken([string]$Text) {
    $t = ([string]$Text).Trim()
    if (-not $t) { return '' }
    $m = [regex]::Match($t, '(\d+(?:\.\d+)+)\s*$')
    if ($m.Success) { return $m.Groups[1].Value }
    $m = [regex]::Match($t, '^[^.]*\.([0-9A-Za-z]+)$')
    if ($m.Success) { return $m.Groups[1].Value }
    $m = [regex]::Match($t, '[0-9][0-9A-Za-z]{2,3}[vV]([0-9A-Za-z]+)$')
    if ($m.Success) { return $m.Groups[1].Value }
    if ($t -match '^[0-9A-Za-z.]+$') { return $t }
    return ''
}

# -1 (a older), 0, 1 (a newer); $null when the two are not comparable (different kinds of numbering). Never guesses.
function Compare-VxBoardVersion([string]$A, [string]$B) {
    $ta = Get-VxBoardVersionToken $A
    $tb = Get-VxBoardVersionToken $B
    if (-not $ta -or -not $tb) { return $null }
    $da = ($ta -match '^\d+(\.\d+)+$'); $db = ($tb -match '^\d+(\.\d+)+$')
    if ($da -or $db) {
        if ($da -and $db) { return (Compare-VxBiosVersion $ta $tb) }
        return $null
    }
    $ra = @([regex]::Matches($ta, '\d+|[A-Za-z]+') | ForEach-Object { $_.Value })
    $rb = @([regex]::Matches($tb, '\d+|[A-Za-z]+') | ForEach-Object { $_.Value })
    $n = [math]::Min($ra.Count, $rb.Count)
    for ($i = 0; $i -lt $n; $i++) {
        $na = ($ra[$i] -match '^\d+$'); $nb = ($rb[$i] -match '^\d+$')
        if ($na -ne $nb) { return $null }
        if ($na) {
            $x = [int64]$ra[$i]; $y = [int64]$rb[$i]
            if ($x -lt $y) { return -1 }
            if ($x -gt $y) { return 1 }
        } else {
            $c = [string]::Compare($ra[$i], $rb[$i], [StringComparison]::OrdinalIgnoreCase)
            if ($c -lt 0) { return -1 }
            if ($c -gt 0) { return 1 }
        }
    }
    if ($ra.Count -lt $rb.Count) { return -1 }
    if ($ra.Count -gt $rb.Count) { return 1 }
    return 0
}

# Verification after the restart: the board numbering for the USB way, the old one for everything else.
function Compare-VxBiosVersionFor([string]$Method, [string]$A, [string]$B) {
    if (@('usb-stick', 'vendor-tool') -contains $Method) { return (Compare-VxBoardVersion $A $B) }
    return (Compare-VxBiosVersion $A $B)
}

# ------------------------------------------------------------------ ASUS (support API)

function ConvertFrom-VxBoardHtml([string]$Html) {
    $t = [string]$Html
    $t = [regex]::Replace($t, '(?i)<br\s*/?>', "`n")
    $t = [regex]::Replace($t, '<[^>]+>', '')
    $t = [System.Net.WebUtility]::HtmlDecode($t) -replace [char]0xA0, ' '
    return $t.Trim().Trim('"').Trim()
}

function ConvertTo-VxBoardDate($Value) {
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd') }
    $Text = [string]$Value
    $d = [datetime]::MinValue
    foreach ($fmt in @('yyyy/MM/dd', 'yyyy-MM-dd', 'MM/dd/yyyy')) {
        if ([datetime]::TryParseExact(([string]$Text).Trim(), $fmt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d.ToString('yyyy-MM-dd') }
    }
    return ''
}

# GetPDBIOS answer -> @{ status; model; releases: [ { version; date; fileName; url; size; sha256; lines[]; flashbackName; critical } ] newest first }
# Only the group "BIOS" counts (the answer also lists audio firmware etc.); beta files (IsRelease 0) are skipped.
function ConvertFrom-VxAsusBiosList([string]$Json, [string]$DownloadBase, [string]$FlashbackRegex) {
    $d = ConvertFrom-VxJsonText $Json
    $o = [ordered]@{ status = [string](Get-VxProp $d 'Status' ''); model = ''; releases = @() }
    $res = Get-VxProp $d 'Result'
    if ($null -eq $res) { return $o }
    $o.model = [string](Get-VxProp $res 'Model' '')
    $rel = New-Object System.Collections.ArrayList
    foreach ($g in @(Get-VxProp $res 'Obj' @())) {
        if ([string](Get-VxProp $g 'Name' '') -ne 'BIOS') { continue }
        foreach ($f in @(Get-VxProp $g 'Files' @())) {
            $ver = ([string](Get-VxProp $f 'Version' '')).Trim()
            if ($ver -notmatch '^\d+$') { continue }
            if ([string](Get-VxProp $f 'IsRelease' '1') -eq '0') { continue }
            $dl = Get-VxProp (Get-VxProp $f 'DownloadUrl') 'Global'
            $u = [string]$dl
            if (-not $u) { continue }
            if ($u.StartsWith('/')) { $u = $DownloadBase.TrimEnd('/') + $u }
            $u = ($u -split '\?')[0]
            $desc = ConvertFrom-VxBoardHtml ([string](Get-VxProp $f 'Description' ''))
            $fb = ''
            if ($FlashbackRegex) { $m = [regex]::Match($desc, $FlashbackRegex); if ($m.Success) { $fb = $m.Groups[1].Value.ToUpperInvariant() } }
            $size = [double]0
            $sm = [regex]::Match([string](Get-VxProp $f 'FileSize' ''), '([\d.]+)\s*(KB|MB|GB)', 'IgnoreCase')
            if ($sm.Success) { $mult = 1KB; if ($sm.Groups[2].Value -match '(?i)MB') { $mult = 1MB } elseif ($sm.Groups[2].Value -match '(?i)GB') { $mult = 1GB }; $size = [double]::Parse($sm.Groups[1].Value, [Globalization.CultureInfo]::InvariantCulture) * $mult }
            [void]$rel.Add([ordered]@{
                    version = $ver; date = (ConvertTo-VxBoardDate (Get-VxProp $f 'ReleaseDate' '')); fileName = ($u -split '/')[-1]; url = $u; size = [int64]$size
                    sha256 = ([string](Get-VxProp $f 'sha256' '')).Trim().ToLowerInvariant()
                    lines = @($desc -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }); flashbackName = $fb
                    critical = ([string](Get-VxProp $f 'Severity' '0') -in @('1', '2', '3'))
                })
        }
    }
    $best = @($rel.ToArray() | Sort-Object -Property @{ Expression = { [int64]$_.version }; Descending = $true }, @{ Expression = { $_.date }; Descending = $true })
    $o.releases = $best
    return $o
}

# ------------------------------------------------------------------ MSI / Gigabyte / ASRock (links the support page itself delivers)

# Text (HTML or JSON) -> download links on the vendor's own download hosts that look like BIOS files.
# -> [ { url; fileName; version; code } ] newest first. The version comes from the file name the vendor chose.
function ConvertFrom-VxBoardLinkPage([string]$Text, $Feed, [string]$ModelKey, [string]$MsCode) {
    $t = ([string]$Text).Replace('\/', '/').Replace('&amp;', '&').Replace('&', '&')
    $hosts = @(@($Feed.downloadHosts) | ForEach-Object { [string]$_ })
    $found = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($m in [regex]::Matches($t, '(?i)https://([a-z0-9.-]+)/[^\s"''<>\\]*?\.zip')) {
        $u = $m.Value
        $h = $m.Groups[1].Value.ToLowerInvariant()
        if ($hosts -notcontains $h) { continue }
        if ($seen.ContainsKey($u.ToLowerInvariant())) { continue }
        $seen[$u.ToLowerInvariant()] = $true
        $pc = [string](Get-VxProp $Feed 'pathContains' '')
        if ($pc -and $u.IndexOf($pc, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        $name = [uri]::UnescapeDataString(($u -split '/')[-1])
        $ver = ''; $code = ''; $ok = $false
        $kind = [string](Get-VxProp $Feed 'versionFrom' '')
        $ukey = ConvertTo-VxBoardKey ([uri]::UnescapeDataString($u))
        # (no "continue" inside a switch: in PowerShell that only leaves the switch)
        if ($kind -eq 'msi') {
            $v = [regex]::Match($name, '^([0-9A-Za-z]{4})v([0-9A-Za-z]+)\.zip$')
            if ($v.Success) {
                $code = $v.Groups[1].Value.ToUpperInvariant(); $ver = $v.Groups[2].Value.ToUpperInvariant()
                $ok = (-not $MsCode -or $code -eq $MsCode)
            }
        } elseif ($kind -eq 'gigabyte') {
            $v = [regex]::Match($name, '(?i)[_-]([a-z]\d+[a-z]?)\.zip$')
            if ($v.Success) { $ver = $v.Groups[1].Value.ToUpperInvariant(); $ok = (-not $ModelKey -or (Test-VxBoardKeyIn $ukey $ModelKey)) }
        } elseif ($kind -eq 'asrock') {
            $v = [regex]::Match($name, '\(\s*(\d+(?:\.\d+)+)\s*\)')
            if (-not $v.Success) { $v = [regex]::Match($name, '[_-](\d+\.\d+(?:\.\d+)?)(?=[^0-9.]|$)') }
            if ($v.Success) { $ver = $v.Groups[1].Value; $ok = (-not $ModelKey -or (Test-VxBoardKeyIn $ukey $ModelKey)) }
        }
        if (-not $ok) { continue }
        [void]$found.Add([ordered]@{ url = $u; fileName = $name; version = $ver; code = $code })
    }
    # newest first: only versions that compare; incomparable ones keep the page order
    $list = @($found.ToArray())
    for ($i = 1; $i -lt $list.Count; $i++) {
        $x = $list[$i]; $j = $i - 1
        while ($j -ge 0 -and ((Compare-VxBoardVersion ([string]$x.version) ([string]$list[$j].version)) -eq 1)) { $list[$j + 1] = $list[$j]; $j-- }
        $list[$j + 1] = $x
    }
    return $list
}

# The official support page says "no" to automatic readers (Akamai / Imperva): a 403, or a tiny script stub with no links.
function Test-VxBoardBotWall([string]$Text) {
    return ([string]$Text -match '(?i)_Incapsula_Resource|Access Denied|errors\.edgesuite\.net|Request unsuccessful|captcha')
}

# ------------------------------------------------------------------ the finder

function Get-VxBoardFeedUrl($Feed, $Identity) {
    $u = [string]$Feed.url
    $u = $u.Replace('{model}', [uri]::EscapeDataString([string]$Identity.model)).Replace('{slug}', [string]$Identity.slug)
    $u = $u.Replace('{platform}', [string]$Identity.platform)
    return $u
}

# -> the same shape as Find-VxBiosLatest, plus extra.board = @{ vendor; flashbackName; boardCode; verified; fileName }
function Find-VxBoardBiosLatest($Identity, $Vendor, $Bf) {
    $v = [string]$Identity.vendor
    $o = [ordered]@{ source = 'board-feed'; sourceName = ''; sourceUrl = ''; found = $false; reason = ''; latest = $null; changelogLines = @(); changelogUrl = ''; plain = @(); extra = $null }
    $bv = Get-VxProp $Bf.vendors $v
    if ($null -eq $bv) { $o.reason = 'Für dieses Mainboard kennt VELOX keine Quelle.'; return $o }
    $feed = $bv.feed
    $name = [string]$bv.name
    $o.sourceName = $name + ' Support'
    $supportUrl = [string](Get-VxProp $bv 'supportPage' '')
    if ($supportUrl) { $supportUrl = (Get-VxBoardFeedUrlFrom $supportUrl $Identity) } else { $supportUrl = [string]$bv.supportUrl }
    $o.changelogUrl = $supportUrl
    $blocked = ('Die Support-Seite von ' + $name + ' lässt VELOX gerade nicht lesen (Bot-Schutz des Herstellers). Das ist kein Fehler an deinem PC. Lade die BIOS-Datei im Browser von der offiziellen Seite – VELOX findet sie dann im Download-Ordner und legt sie auf den Stick.')
    if (-not [string]$Identity.model) { $o.reason = 'Der Name deines Mainboards ließ sich nicht lesen – deshalb kann VELOX die richtige Datei nicht sicher bestimmen.'; return $o }
    try {
        $url = Get-VxBoardFeedUrl $feed $Identity
        $o.sourceUrl = $url
        $text = $null
        try { $text = Get-VxBiosOfficialText $url @($feed.hosts) 6291456 }
        catch {
            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
            Write-VxFileLog 'warn' ('BIOS-Update (' + $v + '): ' + $_.Exception.Message)
            $o.reason = $blocked
            return $o
        }
        $rel = $null
        if ([string]$feed.kind -eq 'asus-api') {
            $parsed = $null
            try { $parsed = ConvertFrom-VxAsusBiosList $text ([string]$feed.downloadBase) ([string]$bv.flashback.renameRegex) } catch { $parsed = $null }
            if ($null -eq $parsed) { $o.reason = 'Die Antwort von ASUS war anders aufgebaut als erwartet – VELOX kann die neueste Version gerade nicht prüfen.'; return $o }
            if ([string]$parsed.status -ne 'SUCCESS' -or -not $parsed.model) { $o.reason = 'ASUS kennt diesen Boardnamen („' + [string]$Identity.model + '“) auf der Support-Seite nicht genau so – VELOX nimmt deshalb keine Datei.'; return $o }
            if ((ConvertTo-VxBoardKey ([string]$parsed.model)) -ne [string]$Identity.key) { $o.reason = 'ASUS antwortet für ein anderes Board („' + [string]$parsed.model + '“) – VELOX nimmt deshalb keine Datei.'; return $o }
            if (@($parsed.releases).Count -eq 0) { $o.reason = 'ASUS listet für dieses Board keine BIOS-Datei.'; return $o }
            $r0 = $parsed.releases[0]
            $rel = [ordered]@{ version = [string]$r0.version; date = [string]$r0.date; fileName = [string]$r0.fileName; url = [string]$r0.url; size = [int64]$r0.size; hashAlgo = 'sha256'; hash = [string]$r0.sha256; critical = [bool]$r0.critical; flashbackName = [string]$r0.flashbackName }
            $o.changelogLines = @($r0.lines)
            $o.extra = [ordered]@{ board = [ordered]@{ vendor = $v; flashbackName = [string]$r0.flashbackName; boardCode = ''; verified = $true; fileName = [string]$r0.fileName; releases = @($parsed.releases | Select-Object -First 5 | ForEach-Object { [ordered]@{ version = $_.version; date = $_.date } }) } }
        } else {
            $links = @(ConvertFrom-VxBoardLinkPage $text $feed ([string]$Identity.key) ([string]$Identity.msCode))
            if ($links.Count -eq 0) {
                if ((Test-VxBoardBotWall $text) -or $text.Length -lt 2048) { $o.reason = $blocked }
                else { $o.reason = ('Auf der Support-Seite von ' + $name + ' hat VELOX keine BIOS-Datei für „' + [string]$Identity.model + '“ erkannt. Das kann an einer geänderten Seite liegen.') }
                return $o
            }
            $l0 = $links[0]
            $rel = [ordered]@{ version = [string]$l0.version; date = ''; fileName = [string]$l0.fileName; url = [string]$l0.url; size = 0; hashAlgo = ''; hash = ''; critical = $false; flashbackName = '' }
            $o.extra = [ordered]@{ board = [ordered]@{ vendor = $v; flashbackName = ''; boardCode = [string]$l0.code; verified = $false; fileName = [string]$l0.fileName; releases = @($links | Select-Object -First 5 | ForEach-Object { [ordered]@{ version = $_.version; date = '' } }) } }
        }
        # the download must come from the vendor's own download host - checked here, again by the download itself
        $du = [uri][string]$rel.url
        if ($du.Scheme -ne 'https' -or @($feed.downloadHosts | Where-Object { [string]::Equals([string]$_, $du.Host, [StringComparison]::OrdinalIgnoreCase) }).Count -eq 0) { $o.reason = 'Die Download-Adresse gehört nicht zum Hersteller – VELOX nimmt sie nicht.'; return $o }
        $fbn = [string]$rel.flashbackName
        $fl = $bv.flashback
        if (-not $fbn -and $null -ne $fl -and [string]$fl.rename -eq 'fixed') { $fbn = [string]$fl.fixedName }
        $o.extra.board.flashbackName = $fbn
        $o.found = $true
        $o.latest = [ordered]@{ version = [string]$rel.version; date = [string]$rel.date; fileName = [string]$rel.fileName; url = [string]$rel.url; size = [int64]$rel.size; hashAlgo = [string]$rel.hashAlgo; hash = [string]$rel.hash; critical = [bool]$rel.critical; rollback = $false; infoUrl = $supportUrl; installCmd = '' }
        if ($o.changelogLines.Count -gt 0) { $o.plain = @(Get-VxBiosPlainHints $o.changelogLines) }
        if (-not [string]$rel.hash) { $o.plain = @($o.plain) + ($name + ' liefert für diese Datei keine Prüfsumme. VELOX prüft deshalb zusätzlich, ob die Datei zu deinem Board gehört.') }
    } catch {
        $o.found = $false
        $o.reason = 'Die Versionsabfrage beim Hersteller hat nicht geklappt: ' + [string]$_.Exception.Message
        Write-VxFileLog 'warn' ('BIOS-Update: ' + $_.Exception.Message)
        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
    }
    return $o
}

function Get-VxBoardFeedUrlFrom([string]$Template, $Identity) {
    return ($Template.Replace('{model}', [uri]::EscapeDataString([string]$Identity.model)).Replace('{slug}', [string]$Identity.slug).Replace('{platform}', [string]$Identity.platform))
}

# ------------------------------------------------------------------ the package: download, unzip, does it fit this board?

# Safe unzip: only file names (no folders, no "..", no absolute paths), at most 40 entries, at most 192 MB in total.
# -> [ { name; path; size } ]
function Expand-VxBoardZip([string]$ZipPath, [string]$DestDir) {
    try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue } catch { $null = $_ }
    if ([IO.Directory]::Exists($DestDir)) { [IO.Directory]::Delete($DestDir, $true) }
    [void][IO.Directory]::CreateDirectory($DestDir)
    $out = New-Object System.Collections.ArrayList
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        if ($zip.Entries.Count -gt 40) { throw 'Das Paket enthält ungewöhnlich viele Dateien – VELOX entpackt es nicht.' }
        $total = [int64]0
        foreach ($e in $zip.Entries) {
            if (-not $e.Name) { continue }
            $leaf = [IO.Path]::GetFileName([string]$e.Name)
            if (-not $leaf -or $leaf -ne [string]$e.Name -or $leaf.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $leaf.StartsWith('.')) { continue }
            $total += [int64]$e.Length
            if ($total -gt 192MB) { throw 'Das Paket ist entpackt größer als erwartet – VELOX entpackt es nicht.' }
            $dest = [IO.Path]::Combine($DestDir, $leaf)
            $in = $e.Open()
            try {
                $fs = [IO.File]::Open($dest, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
                try { $in.CopyTo($fs) } finally { $fs.Dispose() }
            } finally { $in.Dispose() }
            [void]$out.Add([ordered]@{ name = $leaf; path = $dest; size = [int64]$e.Length })
        }
    } finally { $zip.Dispose() }
    return $out.ToArray()
}

# Which file of the package is the BIOS image for this board? Strict where the vendor names its files after the board.
# -> @{ ok; file (the entry); reason }
function Test-VxBoardFileFit([string]$Vendor, $Identity, $Latest, $Files) {
    $res = [ordered]@{ ok = $false; file = $null; reason = '' }
    $skip = '(?i)\.(exe|txt|pdf|md|rtf|url|html?|docx?|ini|bat|cmd|msi|dll|sys|inf|cat|jpg|png)$'
    $cands = @(@($Files) | Where-Object { [string]$_.name -notmatch $skip })
    if ($Vendor -eq 'asus') { $cands = @($cands | Where-Object { [string]$_.name -match '(?i)\.cap$' }) }
    if ($cands.Count -eq 0) { $res.reason = 'Im Paket steckt keine BIOS-Datei.'; return $res }
    $best = @($cands | Sort-Object -Property size -Descending)[0]
    if ([int64]$best.size -gt 64MB) { $res.reason = 'Die BIOS-Datei ist größer als erwartet.'; return $res }
    $nameKey = ConvertTo-VxBoardKey ([string]$best.name)
    switch ($Vendor) {
        'asus' {
            # ASUS names the image like the package: <MODEL>-ASUS-<version>.CAP
            $want = [IO.Path]::GetFileNameWithoutExtension([string]$Latest.fileName)
            if ((ConvertTo-VxBoardKey ([IO.Path]::GetFileNameWithoutExtension([string]$best.name))) -ne (ConvertTo-VxBoardKey $want)) { $res.reason = 'Die BIOS-Datei im Paket heißt „' + [string]$best.name + '“ – erwartet war „' + $want + '.CAP“. VELOX nimmt sie nicht.'; return $res }
            if ($Identity.key -and -not (Test-VxBoardKeyIn $nameKey ([string]$Identity.key))) { $res.reason = 'Der Name der BIOS-Datei enthält deinen Boardnamen nicht. VELOX nimmt sie nicht.'; return $res }
        }
        'msi' {
            $code = ''
            $m = [regex]::Match([string]$Latest.fileName, '^([0-9A-Za-z]{4})v')
            if ($m.Success) { $code = $m.Groups[1].Value.ToUpperInvariant() }
            if ([string]$Identity.msCode -and $code -and $code -ne [string]$Identity.msCode) { $res.reason = 'Die Datei gehört zum MSI-Board MS-' + $code + ', dein Board ist MS-' + [string]$Identity.msCode + '.'; return $res }
            $c2 = $code; if (-not $c2) { $c2 = [string]$Identity.msCode }
            if (-not $c2) { $res.reason = 'VELOX kennt die MS-Nummer deines MSI-Boards nicht und kann die Datei deshalb nicht sicher zuordnen.'; return $res }
            if ($best.name.ToUpperInvariant().IndexOf($c2, [StringComparison]::Ordinal) -lt 0) { $res.reason = 'Die BIOS-Datei „' + [string]$best.name + '“ enthält die Board-Nummer ' + $c2 + ' nicht. VELOX nimmt sie nicht.'; return $res }
        }
        default {
            # Gigabyte / ASRock: the package file name carries the model; the BIOS image must too (ASRock) or at least the package must
            $pk = ConvertTo-VxBoardKey ([uri]::UnescapeDataString([string]$Latest.fileName))
            if ($Identity.key -and -not (Test-VxBoardKeyIn $pk ([string]$Identity.key)) -and -not (Test-VxBoardKeyIn $nameKey ([string]$Identity.key))) { $res.reason = 'Weder Paket noch Datei nennen deinen Boardnamen („' + [string]$Identity.model + '“). VELOX nimmt sie nicht.'; return $res }
        }
    }
    $res.ok = $true; $res.file = $best
    return $res
}

# The flashback file name for this package ('' = none known / none exists).
function Get-VxBoardFlashbackName([string]$Vendor, $Bf, $Offer) {
    $bv = Get-VxProp $Bf.vendors $Vendor
    $fl = Get-VxProp $bv 'flashback'
    if ($null -eq $fl) { return '' }
    $b = Get-VxProp (Get-VxProp $Offer 'extra') 'board'
    $n = [string](Get-VxProp $b 'flashbackName' '')
    if ($n) { return $n }
    if ([string]$fl.rename -eq 'fixed') { return [string]$fl.fixedName }
    return ''
}

# Download the package from the vendor's host (https, host list, size cap, checksum when the vendor gives one) and unzip it.
# The Testmodus builds a small package from the fixture instead of touching the network.
# -> @{ zipPath; dir; files[]; hashChecked; bytes }
function Get-VxBoardPackage($Offer, $Bv, [string]$WorkDir) {
    $ctx = $global:VxCtx
    $bd = Get-VxBoardFlashData
    $latest = $Offer.latest
    $name = [string]$latest.fileName
    if (-not $name -or $name -ne [IO.Path]::GetFileName($name) -or $name -notmatch '(?i)\.zip$') { throw 'Der Dateiname der Hersteller-Datei ist nicht in Ordnung.' }
    $zip = [IO.Path]::Combine($WorkDir, $name)
    $hashChecked = $false
    if ($ctx.Simulate -or -not $ctx.Windows) {
        $sim = Get-VxBiosSimAuto
        $bs = $null
        if ($null -ne $sim -and $sim.ContainsKey('update') -and $null -ne $sim.update -and $sim.update.ContainsKey('board')) { $bs = $sim.update.board }
        if ($null -eq $bs) { throw 'Keine Verbindung zum Hersteller (Testmodus).' }
        [void]$sim.calls.Add(('download ' + [string]$latest.url))
        if ([bool](Get-VxProp $bs 'downloadFails' $false)) { throw 'Die Datei konnte nicht geladen werden (Testmodus).' }
        New-VxSimBoardZip $zip $bs
        if ([string]$latest.hash) {
            $want = [string]$latest.hash
            if ([string](Get-VxProp $bs 'hash' 'ok') -eq 'wrong') { $want = ('0' * 64) }
            elseif ([string](Get-VxProp $bs 'hash' 'ok') -eq 'ok') { $want = (Get-VxBiosHashHex $zip ([string]$latest.hashAlgo)) }
            $have = Get-VxBiosHashHex $zip ([string]$latest.hashAlgo)
            if ($have -ne $want.ToLowerInvariant()) { try { [IO.File]::Delete($zip) } catch { $null = $_ }; throw 'Die Prüfsumme stimmt nicht mit der des Herstellers überein. Die Datei wurde verworfen und nicht benutzt.' }
            $hashChecked = $true
        }
    } else {
        $maxBytes = [long]([int](Get-VxProp $bd.usb 'maxPackageMB' 64)) * 1MB
        $hosts = @(@($Bv.feed.downloadHosts) | ForEach-Object { [string]$_ })
        $null = Save-VxOfficialDownload ([string]$latest.url) $zip $hosts ([string]$latest.hashAlgo) ([string]$latest.hash) $maxBytes ('BIOS-Datei von ' + [string]$Bv.name)
        $hashChecked = [bool][string]$latest.hash
    }
    Set-VxProgress 0.5 'Entpacke die BIOS-Datei ...'
    $dir = [IO.Path]::Combine($WorkDir, 'board-' + [IO.Path]::GetFileNameWithoutExtension($name))
    $files = @(Expand-VxBoardZip $zip $dir)
    return [ordered]@{ zipPath = $zip; dir = $dir; files = $files; hashChecked = $hashChecked; bytes = [int64](Get-Item -LiteralPath $zip).Length }
}

# Testmodus: a tiny package that looks like the vendor's (the fixture names the files: board.zip = [ { name, size } ]).
function New-VxSimBoardZip([string]$Path, $Bs) {
    try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue } catch { $null = $_ }
    if ([IO.File]::Exists($Path)) { [IO.File]::Delete($Path) }
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Create, [IO.FileAccess]::ReadWrite)
    try {
        $za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($f in @($Bs.zip)) {
                $e = $za.CreateEntry([string]$f.name)
                $st = $e.Open()
                try {
                    $n = [int](Get-VxProp $f 'size' 2048)
                    $b = New-Object byte[] $n
                    for ($i = 0; $i -lt $n; $i++) { $b[$i] = [byte](($i * 7 + 13) % 251) }
                    $st.Write($b, 0, $n)
                } finally { $st.Dispose() }
            }
        } finally { $za.Dispose() }
    } finally { $fs.Dispose() }
}
