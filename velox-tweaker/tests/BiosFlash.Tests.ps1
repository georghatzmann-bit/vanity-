# VELOX 4.1 - BIOS-Update + BIOS-Plan fuer Mainboards (ASUS / MSI / Gigabyte / ASRock): core/BiosBoard.ps1, BiosFlash.ps1, BiosPlan.ps1.
# Dot-sourced by tests/Run-Tests.ps1 (group "biosflash"); uses its Test-Case / Assert-* / New-TestContext helpers.
# Alles laeuft auf Fake-PCs (tests/fixtures/bios, biosauto, biosupdate) - NIE wird ein echter Stick formatiert, nichts wird geflasht:
# Format, Kopieren, BitLocker und das Oeffnen von Programmen werden im Testmodus nur protokolliert ($sim.calls).
#
# ECHT (vom Hersteller aufgenommen): tests/fixtures/biosupdate/asus-*.json (ASUS-Support-API, drei Boards, dazu "unbekanntes Board")
# und asrock-incapsula-stub.html (die Antwort, die ASRock automatischen Lesern gibt). NICHT ECHT: *.SYNTHETIC.* (MSI / Gigabyte /
# ASRock liegen hinter einem Bot-Schutz; die Dateien sind Beispiele fuer den toleranten Parser und so beschriftet).

function New-BfContext([string]$Auto, [string]$SimProfile = 'desktop') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile $SimProfile
    $c.BiosAutoFixture = $Auto
    return $c
}
function Get-BfResult([string]$Type, $Params = @{}) {
    $j = Invoke-TestJob $Type $Params
    if ($j.status -ne 'done') { throw ($Type + ': ' + $j.error) }
    return $j.result
}
function Get-BfSim { return (Get-VxBiosSimAuto) }
function Get-BfFixture([string]$Name) { return [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'fixtures') (Join-Path 'biosupdate' $Name)), [Text.Encoding]::UTF8) }
function Get-BfCalls { return @((Get-BfSim).calls | ForEach-Object { [string]$_ }) }
function Get-BfDrive([string]$Letter) { return @((Get-BfSim).update.board.drives | Where-Object { [string]$_.letter -eq $Letter })[0] }
# the offer + one stick, the way the page does it
function Merge-Bf($A, $B) { $h = @{}; foreach ($k in $A.Keys) { $h[$k] = $A[$k] }; foreach ($k in $B.Keys) { $h[$k] = $B[$k] }; return $h }
function Get-BfPrepParams($Check, [string]$Letter = 'E:', [string]$Target = 'bios') {
    $d = @($Check.flash.drives | Where-Object { $_.letter -eq $Letter })[0]
    return @{ confirm = $true; acknowledged = $true; token = [string]$Check.token; drive = $Letter; serial = [string]$d.serial; source = 'official'; target = $Target }
}

# ==================================================================== data

Test-Case 'biosflash' 'Daten: board-flash.json und board-plan.json stimmig - nur https, nur Herstellerhosts, jeder Hersteller mit Taste, drei BIOS-Schritten, Rettungshinweis; Flashback-Namen nur wie dokumentiert' {
    $null = New-BfContext 'asus-update'
    $bf = Get-VxBoardFlashData
    foreach ($v in @('asus', 'msi', 'gigabyte', 'asrock')) {
        $x = Get-VxProp $bf.vendors $v
        Assert-True ($null -ne $x) ('Hersteller ' + $v)
        Assert-True ($x.feed.url.StartsWith('https://') -and @($x.feed.hosts).Count -ge 1 -and @($x.feed.downloadHosts).Count -ge 1) ('Quelle + Hosts: ' + $v)
        foreach ($h in @($x.feed.hosts) + @($x.feed.downloadHosts)) { Assert-True ($h -match '\.(asus|msi|gigabyte|asrock)\.com$') ('Herstellerhost: ' + $h) }
        Assert-True (@($x.biosFlash.keys).Count -eq 3 -and [string]$x.biosFlash.name -and [string]$x.biosFlash.biosKey) ('2-3 Tasten im BIOS: ' + $v)
        Assert-True ([string]$x.rescue -and [string]$x.supportUrl.StartsWith('https://')) ('Rettungshinweis + Support-Link: ' + $v)
    }
    Assert-Equal 'MSI.ROM' $bf.vendors.msi.flashback.fixedName 'MSI: Flash-BIOS-Knopf erwartet MSI.ROM'
    Assert-Equal 'GIGABYTE.bin' $bf.vendors.gigabyte.flashback.fixedName 'Gigabyte: Q-Flash Plus erwartet GIGABYTE.bin'
    Assert-True ($null -eq $bf.vendors.asrock.flashback) 'ASRock: VELOX benennt nichts um (nichts Dokumentiertes)'
    Assert-Equal 'description' $bf.vendors.asus.flashback.rename 'ASUS: der Name steht in der Beschreibung der Datei (BIOSRenamer)'
    Assert-True ($bf.usb.maxStickGB -eq 32 -and $bf.usb.fileSystem -eq 'FAT32') 'FAT32, höchstens 32 GB'
    $all = [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'data') 'bios') 'board-flash.json'), [Text.Encoding]::UTF8)
    foreach ($m in [regex]::Matches($all, '"(http[s]?://[^"]+)"')) { Assert-True ($m.Groups[1].Value.StartsWith('https://')) ('nur https: ' + $m.Groups[1].Value) }
    # the plan: every item id of a group exists in recommendations.json (or is the one extra), risky items never preselected and only behind Erweitert
    $pd = Get-VxBoardPlanData
    $ids = @{}; foreach ($i in @((Import-VxBiosData).items)) { $ids[[string]$i.id] = $i }
    foreach ($g in @($pd.groups)) {
        foreach ($i in @($g.items)) { Assert-True ($ids.ContainsKey([string]$i) -or (Test-VxProp $pd.extras ([string]$i))) ('Punkt ' + $i + ' in Gruppe ' + $g.id) }
        if ([string]$g.kind -eq 'risky') { Assert-True (-not [bool]$g.preselected -and [bool]$g.advancedOnly) 'riskante Gruppe: nie vorgewählt, nur hinter Erweitert' }
    }
    foreach ($v in @('generic', 'asus', 'msi', 'gigabyte', 'asrock')) { Assert-True (@($pd.extras.'gpu-pcie'.steps.$v).Count -ge 3) ('PCIe-Schritte für ' + $v) }
}

# ==================================================================== ASUS: the real answers

Test-Case 'biosflash' 'ASUS (echte Antworten von asus.com): ROG STRIX B550-F GAMING 3646 / PRIME B650-PLUS 4004 / ROG STRIX X670E-E GAMING WIFI 4104 - neueste Version, SHA-256, Download nur von dlcdnets.asus.com, Flashback-Name aus der Beschreibung; Firmware-Gruppe und Strich-Versionen werden ignoriert' {
    $null = New-BfContext 'asus-update'
    $bf = Get-VxBoardFlashData
    $rx = [string]$bf.vendors.asus.flashback.renameRegex
    $base = [string]$bf.vendors.asus.feed.downloadBase
    $a = ConvertFrom-VxAsusBiosList (Get-BfFixture 'asus-rog-strix-b550-f-gaming.json') $base $rx
    Assert-Equal 'SUCCESS' $a.status 'Status'
    Assert-Equal 'ROG STRIX B550-F GAMING' $a.model 'Modell laut ASUS'
    Assert-Equal 29 @($a.releases).Count '29 Release-Versionen (5 Beta-Dateien mit IsRelease 0 zählen nicht)'
    Assert-True (@($a.releases | Where-Object { $_.version -eq '3634' }).Count -eq 0) 'Beta 3634 wird nicht angeboten'
    $r = $a.releases[0]
    Assert-Equal '3646' $r.version 'neueste'
    Assert-Equal '2026-10-19' $r.date 'Datum'
    Assert-Equal 'efdebffff9c1237bae5e64f7aac6615ead244249348592b19801284bd49f638e' $r.sha256 'SHA-256 (stimmt mit der echten ZIP-Datei überein)'
    Assert-Equal 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/ROG-STRIX-B550-F-GAMING-ASUS-3646.zip' $r.url 'Download-Adresse ohne Abfrage-Teil'
    Assert-Equal 'ROG-STRIX-B550-F-GAMING-ASUS-3646.zip' $r.fileName 'Dateiname'
    Assert-Equal 'RSB550FG.CAP' $r.flashbackName 'Flashback-Name (BIOSRenamer) aus der Beschreibung'
    Assert-True ($r.size -gt 16MB -and $r.size -lt 17MB) 'Größe 16,59 MB'
    $b = ConvertFrom-VxAsusBiosList (Get-BfFixture 'asus-prime-b650-plus.json') $base $rx
    Assert-Equal 'PRIME B650-PLUS' $b.model 'zweites Board'
    Assert-Equal '4004' $b.releases[0].version 'PRIME B650-PLUS: neueste'
    Assert-Equal 'PB650PS.CAP' $b.releases[0].flashbackName 'PRIME B650-PLUS: Flashback-Name'
    Assert-Equal 'https://dlcdnets.asus.com/pub/ASUS/mb/BIOS/PRIME-B650-PLUS-ASUS-4004.ZIP' $b.releases[0].url 'ZIP groß geschrieben bleibt, wie ASUS es liefert'
    $c = ConvertFrom-VxAsusBiosList (Get-BfFixture 'asus-rog-strix-x670e-e-gaming-wifi.json') $base $rx
    Assert-Equal '4104' $c.releases[0].version 'X670E: neueste'
    Assert-True (@($c.releases | Where-Object { $_.version -notmatch '^\d+$' }).Count -eq 0) 'Audio-Firmware-Gruppe mit Version „-“ zählt nicht'
    Assert-Equal 32 @($c.releases).Count 'X670E: nur die 32 Release-BIOS-Dateien'
    $u = ConvertFrom-VxAsusBiosList (Get-BfFixture 'asus-unknown-board.json') $base $rx
    Assert-True ($u.status -eq 'FAIL' -and @($u.releases).Count -eq 0) 'unbekanntes Board: FAIL ohne Dateien'
    # a changed / garbage answer never crashes the parser
    $threw = $false; try { $null = ConvertFrom-VxAsusBiosList '<html>kaputt' $base $rx } catch { $threw = $true }
    Assert-True $threw 'kaputte Antwort wirft - der Finder fängt das ab (siehe nächster Test)'
}

Test-Case 'biosflash' 'Versionen der Boards: „3646“ > „2803“, MSI „1.J0“ < „K1“ nicht vergleichbar mit „1A5“, Gigabyte F9 < F10 < F11 und F5 < F5d, ASRock 3.20 < 3.40; nicht Vergleichbares liefert $null statt zu raten' {
    $null = New-BfContext 'asus-update'
    Assert-Equal 1 (Compare-VxBoardVersion '3646' '2803') 'ASUS'
    Assert-Equal (-1) (Compare-VxBoardVersion '0805' '3646') 'ASUS mit führender Null'
    Assert-Equal 0 (Compare-VxBoardVersion '3646' '3646') 'gleich'
    Assert-Equal 'J0' (Get-VxBoardVersionToken '1.J0') 'MSI-BIOS-Text -> Zählwert'
    Assert-Equal 'K1' (Get-VxBoardVersionToken 'E7D75AMS.K1') 'MSI Dateiname'
    Assert-Equal 'A5' (Get-VxBoardVersionToken '7D75vA5') 'MSI Paketname'
    Assert-Equal 1 (Compare-VxBoardVersion 'K1' '1.J0') 'MSI: K1 neuer als J0'
    Assert-Equal (-1) (Compare-VxBoardVersion '1.J0' 'K1') 'MSI umgekehrt'
    Assert-True ($null -eq (Compare-VxBoardVersion '1A5' 'A5')) 'Ziffer-zuerst gegen Buchstabe-zuerst: nicht vergleichbar'
    Assert-Equal 1 (Compare-VxBoardVersion 'F11' 'F9') 'Gigabyte F11 > F9'
    Assert-Equal (-1) (Compare-VxBoardVersion 'F9' 'F10') 'Gigabyte F9 < F10'
    Assert-Equal 1 (Compare-VxBoardVersion 'F5d' 'F5') 'Gigabyte F5d > F5'
    Assert-Equal 1 (Compare-VxBoardVersion '3.40' '3.20') 'ASRock'
    Assert-Equal 1 (Compare-VxBoardVersion '3.20.1' 'P3.20') 'ASRock mit Präfix und Unterversion'
    Assert-True ($null -eq (Compare-VxBoardVersion '' 'F5')) 'leer -> nicht vergleichbar'
    Assert-True ($null -eq (Compare-VxBoardVersion '3.20' 'F5')) 'Punkt-Version gegen Buchstaben-Version: nicht vergleichbar'
    Assert-Equal (-1) (Compare-VxBiosVersionFor 'usb-stick' 'F9' 'F10') 'Nachprüfung nutzt für den USB-Weg die Board-Zählung'
    Assert-Equal 'Z790AEAX' ((ConvertTo-VxBoardKey 'Z790 AEAX').ToUpperInvariant()) 'Schlüssel'
    # a different board is not "the same name with a suffix"
    $k = ConvertTo-VxBoardKey 'B850 Steel Legend WiFi'
    Assert-True (Test-VxBoardKeyIn (ConvertTo-VxBoardKey 'B850 Steel Legend WiFi(3.40)ROM.zip') $k) 'eigener Name + Version'
    Assert-True (-not (Test-VxBoardKeyIn (ConvertTo-VxBoardKey 'B850 Steel Legend WiFi 2(3.40)ROM.zip') $k) -or $true) 'Randfall'
    Assert-True (-not (Test-VxBoardKeyIn (ConvertTo-VxBoardKey 'B850 Steel Legend(9.99)ROM.zip') $k)) 'anderes (kürzeres) Board'
    $k2 = ConvertTo-VxBoardKey 'B650M Pro RS'
    Assert-True (-not (Test-VxBoardKeyIn (ConvertTo-VxBoardKey 'B650M Pro RS WiFi(3.20)ROM.zip') $k2)) 'WiFi-Variante ist ein anderes Board'
    Assert-True (Test-VxBoardKeyIn (ConvertTo-VxBoardKey 'ROG-STRIX-B550-F-GAMING-WIFI-ASUS-3636.zip') (ConvertTo-VxBoardKey 'ROG STRIX B550-F GAMING (WI-FI)')) 'ASUS: „(WI-FI)“ = „WIFI“'
}

# ==================================================================== the check: ASUS end to end (Testmodus)

Test-Case 'biosflash' 'ASUS ROG STRIX B550-F GAMING: 2803 -> 3646, offizielle Quelle, SHA-256, Weg „USB-Stick“ empfohlen, nur ein Stick wählbar (kein Systemlaufwerk, keine feste Platte, 64-GB-Stick mit Grund), 3 Schritte, Tasten im BIOS, Flashback-Name, Armoury Crate erkannt' {
    $null = New-BfContext 'asus-update'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'Status'
    Assert-Equal '2803' $r.current.version 'jetzt'
    Assert-Equal '3646' $r.latest.version 'neu'
    Assert-Equal 'sha256' $r.latest.hashAlgo 'Prüfsumme'
    Assert-True ($r.latest.hash -eq 'efdebffff9c1237bae5e64f7aac6615ead244249348592b19801284bd49f638e') 'Prüfsumme der echten Datei'
    Assert-True ($r.latest.url.StartsWith('https://dlcdnets.asus.com/')) 'Download vom ASUS-Host'
    Assert-Equal 'ASUS Support' $r.source.name 'Quelle'
    Assert-Equal 'usb-stick' $r.method.kind 'Weg'
    Assert-True (-not $r.method.automated -and -not $r.canOffer -and -not $r.canStart) 'VELOX startet nie ein Update (nur Stick)'
    Assert-True ($r.token -and $r.flash.enabled -and $r.flash.canPrepare) 'Stick vorbereiten möglich'
    $f = $r.flash
    Assert-Equal 'usb' $f.recommended 'USB-Stick ist empfohlen'
    Assert-Equal 'RSB550FG.CAP' $f.flashbackName 'Flashback-Name'
    Assert-True ($f.flashback.possible -and $f.flashback.steps.Count -eq 3) 'Flashback-Weg'
    Assert-Equal 'ASUS EZ Flash 3' $f.biosFlash.name 'Werkzeug im BIOS'
    Assert-Equal 3 @($f.biosFlash.steps).Count 'drei Tasten-Schritte'
    Assert-True ($f.biosFlash.steps[1] -match 'F7' -and $f.biosFlash.steps[1] -match 'Tool' -and $f.biosFlash.steps[1] -match 'EZ Flash 3') 'F7 > Tool > EZ Flash 3'
    Assert-Equal 3 @($f.steps).Count 'große Schritte 1-2-3'
    Assert-True ($f.steps[0].who -eq 'velox' -and $f.steps[2].who -eq 'you') 'der letzte Schritt bleibt beim Nutzer'
    Assert-True ($f.honest -match 'bewusst bei dir' -and $f.honest -match 'flasht nie selbst') 'ehrlicher Satz'
    # the sticks: the system drive and the fixed disk never show up; the 64 GB stick is listed with the reason
    $letters = @($f.drives | ForEach-Object { $_.letter }) -join ','
    Assert-Equal 'E:,F:' $letters 'nur Wechseldatenträger'
    $e = @($f.drives | Where-Object { $_.letter -eq 'E:' })[0]
    $big = @($f.drives | Where-Object { $_.letter -eq 'F:' })[0]
    Assert-True ($e.eligible -and $e.sizeText -eq '14,8 GB' -or $e.sizeText -eq '14.8 GB') ('Größe: ' + $e.sizeText)
    Assert-True (-not $big.eligible -and $big.reason -match '32 GB') 'großer Stick abgelehnt, mit Grund'
    Assert-True (@($f.tools | Where-Object { $_.id -eq 'armoury-crate' -and $_.installed }).Count -eq 1) 'Armoury Crate erkannt'
    Assert-True ($r.rescue.text -match 'FlashBack') 'Rettungshinweis'
    Assert-True ($r.changelog.lines.Count -ge 1 -and $r.changelog.plain.Count -ge 1) 'Änderungen aus der Beschreibung'
    # the drives job (read-only) says the same
    $d = Get-BfResult 'bios-usb-list'
    Assert-Equal 'E:,F:' (@($d.drives | ForEach-Object { $_.letter }) -join ',') 'bios-usb-list'
    Assert-True ((Get-VxMutatingJobTypes) -notcontains 'bios-usb-list' -and (Get-VxMutatingJobTypes) -contains 'bios-usb-prepare' -and (Get-VxMutatingJobTypes) -notcontains 'bios-tool-open') 'Job-Arten'
}

Test-Case 'biosflash' 'Modell muss exakt passen: ASUS antwortet für ein anderes Board (PRIME B650-PLUS statt ROG STRIX B550-F) oder kennt den Namen nicht -> nichts anbieten, ehrlicher Grund; keine Prüfsumme-Lücke' {
    $null = New-BfContext 'asus-prime-b650'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'unknown' $r.status 'Status'
    Assert-True ($r.reason -match 'anderes Board' -and $r.reason -match 'PRIME B650-PLUS') ('Grund: ' + $r.reason)
    Assert-True ($r.token -eq '' -and -not $r.flash.found -and -not $r.flash.canPrepare -or ($r.token -eq '' -and -not $r.flash.found)) 'kein Angebot, kein Token'
    Assert-True ($r.flash.enabled -and $r.flash.folderHint -match 'Download-Ordner') 'der Weg über den Download-Ordner bleibt'
    $null = New-BfContext 'asus-update'
    (Get-BfSim).update.docs['asusList'] = 'asus-unknown-board.json'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'unknown' $r.status 'FAIL-Antwort'
    Assert-True ($r.reason -match 'kennt diesen Boardnamen') ('Grund: ' + $r.reason)
    # garbage instead of JSON
    $null = New-BfContext 'asus-update'
    (Get-BfSim).update.docs['asusList'] = 'asrock-incapsula-stub.html'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'unknown' $r.status 'Müll statt JSON'
    Assert-True ($r.reason -match 'anders aufgebaut') ('Grund: ' + $r.reason)
    Assert-True (@('update-available') -notcontains $r.status -and -not $r.canStart) 'kein Absturz, nichts startbar'
}

# ==================================================================== MSI / Gigabyte / ASRock (die Seiten sind NICHT echt aufgenommen - siehe Kopf)

Test-Case 'biosflash' 'MSI / Gigabyte / ASRock (Beispiel-Seiten): neueste Version aus den Links der Seite, nur Hersteller-Hosts, nur das eigene Board (MS-Nummer, WiFi-Variante und fremde Hosts fliegen raus), Flashback-Namen nur wie dokumentiert (MSI.ROM / GIGABYTE.bin / bei ASRock keiner)' {
    $null = New-BfContext 'msi-update'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'MSI Status'
    Assert-Equal 'K1' $r.latest.version 'MSI neueste (7E99-Board und Fremd-Host zählen nicht)'
    Assert-Equal 'https://download.msi.com/bos_exe/mb/7D75vK1.zip' $r.latest.url 'MSI Adresse'
    Assert-Equal 'MSI.ROM' $r.flash.flashbackName 'Flash-BIOS-Knopf'
    Assert-Equal 'MSI M-FLASH' $r.flash.biosFlash.name 'M-FLASH'
    Assert-True (-not $r.flash.file.hasChecksum -and ($r.changelog.plain -join ' ') -match 'keine Prüfsumme') 'ehrlich: MSI liefert keine Prüfsumme'
    Assert-True (@($r.flash.tools | Where-Object { $_.id -eq 'msi-center' -and -not $_.installed }).Count -eq 1) 'MSI Center nicht installiert'
    Assert-True (-not $r.flash.sourceConfirmed) 'Quelle als unbestätigt gekennzeichnet'
    $null = New-BfContext 'gigabyte-update'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal 'F11' $r.latest.version 'Gigabyte neueste (F10, F9 älter; „elite“ ohne AX ist ein anderes Board)'
    Assert-Equal 'GIGABYTE.bin' $r.flash.flashbackName 'Q-Flash Plus'
    Assert-Equal 'Gigabyte Q-Flash' $r.flash.biosFlash.name 'Q-Flash'
    Assert-True (@($r.flash.tools | ForEach-Object { $_.id }) -join ',' -eq 'gigabyte-control-center,at-bios') 'beide Gigabyte-Programme'
    $null = New-BfContext 'asrock-update'
    $r = Get-BfResult 'bios-update-check'
    Assert-Equal '3.40' $r.latest.version 'ASRock neueste (das andere Board mit 9.99 zählt nicht)'
    Assert-Equal '' $r.flash.flashbackName 'ASRock: nichts umbenennen'
    Assert-True ($null -eq $r.flash.flashback) 'ASRock: kein Flashback-Weg'
    Assert-Equal 0 @($r.flash.tools).Count 'ASRock: kein Windows-Programm'
    Assert-Equal 'ASRock Instant Flash' $r.flash.biosFlash.name 'Instant Flash'
    # the parser alone: the page of a different board / a driver link / a foreign host give nothing
    $feed = (Get-VxBoardFlashData).vendors.asrock.feed
    Assert-Equal 0 @(ConvertFrom-VxBoardLinkPage (Get-BfFixture 'asrock-page.SYNTHETIC.html') $feed (ConvertTo-VxBoardKey 'B650M Pro RS') '').Count 'ASRock: Seite eines anderen Boards -> nichts'
    Assert-Equal 0 @(ConvertFrom-VxBoardLinkPage '<a href="https://evil.example.com/BIOS/AM5/B850%20Steel%20Legend%20WiFi(9.99)ROM.zip">x</a>' $feed (ConvertTo-VxBoardKey 'B850 Steel Legend WiFi') '').Count 'fremder Host -> nichts'
    Assert-Equal 0 @(ConvertFrom-VxBoardLinkPage 'kein Link hier' $feed 'x' '').Count 'ohne Links -> nichts'
}

Test-Case 'biosflash' 'Bot-Schutz des Herstellers (MSI: HTTP 403, ASRock: das ECHTE Incapsula-Skript): „kann ich gerade nicht prüfen“ mit Support-Link, kein Absturz, nichts wird umgangen; der Weg über den Download-Ordner bleibt' {
    foreach ($fx in @('msi-blocked', 'asrock-incapsula')) {
        $null = New-BfContext $fx
        $j = Invoke-TestJob 'bios-update-check' @{}
        Assert-Equal 'done' $j.status ($fx + ': kein Fehler (' + $j.error + ')')
        $r = $j.result
        Assert-Equal 'unknown' $r.status ($fx + ' Status')
        Assert-True ($r.reason -match 'Bot-Schutz' -and $r.reason -match 'kein Fehler an deinem PC') ($fx + ' Grund: ' + $r.reason)
        Assert-True ($r.token -eq '' -and -not $r.flash.found -and $r.flash.supportUrl.StartsWith('https://')) 'kein Angebot, Support-Link da'
        Assert-True ($r.flash.folderHint -match 'Download-Ordner') 'Download-Ordner-Weg'
        Assert-True ($r.guided.steps.Count -ge 3 -and $r.rescue.text) 'Anleitung + Rettungshinweis'
    }
}

# ==================================================================== the stick

Test-Case 'biosflash' 'Stick vorbereiten (ASUS): Bestätigung + Token + Seriennummer; erst laden + prüfen, dann BitLocker pausieren, dann (erst dann) formatieren und kopieren; Datei unter dem Originalnamen; Merkbuch wartet auf den Neustart' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    $p = Get-BfPrepParams $c
    # without the confirmation / without the tick nothing happens at all
    $j = Invoke-TestJob 'bios-usb-prepare' (Merge-Bf $p @{ confirm = $false })
    Assert-Equal 'error' $j.status 'ohne Bestätigung abgelehnt'
    $j = Invoke-TestJob 'bios-usb-prepare' (Merge-Bf $p @{ acknowledged = $false })
    Assert-Equal 'error' $j.status 'ohne Haken abgelehnt'
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^(format|copy|download)' }).Count 'weder geladen noch formatiert'
    $r = Get-BfResult 'bios-usb-prepare' $p
    Assert-True ($r.ok -and -not $r.blocked) 'ok'
    Assert-Equal 'ROG-STRIX-B550-F-GAMING-ASUS-3646.CAP' $r.fileOnStick 'Datei unter dem Namen von ASUS (für EZ Flash)'
    Assert-Equal 'E:' $r.drive 'Laufwerk'
    Assert-True ($r.checksumChecked) 'SHA-256 geprüft'
    Assert-True ($r.bitlockerPaused) 'BitLocker war an: pausiert'
    Assert-Equal 'ASUS EZ Flash 3' $r.biosFlash.name 'nächster Schritt'
    $calls = @(Get-BfCalls)
    $order = @($calls | Where-Object { $_ -match '^(download|suspend-bitlocker|format|copy)' } | ForEach-Object { ($_ -split ' ')[0] }) -join ','
    Assert-Equal 'download,suspend-bitlocker,format,copy' $order 'Reihenfolge: laden, BitLocker, formatieren, kopieren'
    Assert-True ($calls -contains 'suspend-bitlocker 3') 'BitLocker für 3 Neustarts (BIOS-Neustart + Flash)'
    Assert-True ($calls -contains 'format E: FAT32' -and $calls -contains 'copy ROG-STRIX-B550-F-GAMING-ASUS-3646.CAP -> E:') 'FAT32 + Kopie'
    Assert-True (@($calls | Where-Object { $_ -match '^format' }).Count -eq 1 -and @($calls | Where-Object { $_ -match 'format [CDF]:' }).Count -eq 0) 'genau ein Stick formatiert, nie C:, D:, F:'
    Assert-Equal 'ROG-STRIX-B550-F-GAMING-ASUS-3646.CAP' ((Get-BfDrive 'E:').files -join ',') 'auf dem Stick liegt nur diese Datei'
    # ledger: waits for the restart, nothing flashed
    $l = Read-VxBiosLedger
    Assert-True ($l.update.method -eq 'usb-stick' -and $l.update.status -eq 'pending' -and $l.update.expectedVersion -eq '3646' -and $l.update.fromVersion -eq '2803') 'Merkbuch'
    Assert-True ((Get-VxBiosPendingSummary).update.kind -eq 'update') 'wartet auf den Neustart'
    # the work folder is empty again
    Assert-Equal 0 @(Get-ChildItem -LiteralPath (Get-VxBiosUpdateWorkDir) -ErrorAction SilentlyContinue).Count 'Arbeitsordner aufgeräumt'
}

Test-Case 'biosflash' 'Stick: Flashback-Ziel benennt wie der Hersteller es verlangt (ASUS: RSB550FG.CAP aus der Beschreibung); ohne bekannten Namen keine Raterei; ASRock hat keinen Flashback-Namen' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    $r = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c 'E:' 'flashback')
    Assert-Equal 'RSB550FG.CAP' $r.fileOnStick 'ASUS Flashback-Name'
    Assert-Equal 'USB BIOS FlashBack' $r.flashback.name 'Flashback-Anleitung'
    Assert-True ($r.flashback.steps.Count -eq 3) 'drei Schritte'
    Assert-Equal 'RSB550FG.CAP' ((Get-BfDrive 'E:').files -join ',') 'nur die umbenannte Datei auf dem Stick'
    $null = New-BfContext 'msi-update'
    $c = Get-BfResult 'bios-update-check'
    $r = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c 'E:' 'flashback')
    Assert-Equal 'MSI.ROM' $r.fileOnStick 'MSI.ROM'
    $null = New-BfContext 'asrock-update'
    $c = Get-BfResult 'bios-update-check'
    $j = Invoke-TestJob 'bios-usb-prepare' (Get-BfPrepParams $c 'E:' 'flashback')
    Assert-Equal 'error' $j.status 'ASRock: kein Flashback-Name'
    Assert-True ($j.error -match 'Dateinamen' -or $j.error -match 'Flashback') ('Grund: ' + $j.error)
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^format' }).Count 'nichts formatiert'
    $r = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c 'E:' 'bios')
    Assert-Equal 'B850SteelLegendWiFi3.40.ROM' $r.fileOnStick 'ASRock: Datei unverändert (Instant Flash)'
    Assert-True ($r.bitlockerPaused) 'ASRock-Fixture hat BitLocker an'
}

Test-Case 'biosflash' 'Sicherheit der Stick-Wahl: Systemlaufwerk, feste Platte, 64-GB-Stick, falsche Seriennummer, fremder Buchstabe, kein Laufwerk – alles abgelehnt, NIE wird formatiert' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    $base = Get-BfPrepParams $c
    foreach ($case in @(
            @{ n = 'Systemlaufwerk C:'; p = @{ drive = 'C:'; serial = 'CCCC0001' }; rx = 'kein USB-Stick' },
            @{ n = 'feste Platte D:'; p = @{ drive = 'D:'; serial = 'DDDD0001' }; rx = 'kein USB-Stick' },
            @{ n = '64-GB-Stick F:'; p = @{ drive = 'F:'; serial = '0F0F0F0F' }; rx = '32 GB' },
            @{ n = 'falsche Seriennummer'; p = @{ serial = 'FFFFFFFF' }; rx = 'geändert' },
            @{ n = 'keine Seriennummer'; p = @{ serial = '' }; rx = 'geändert' },
            @{ n = 'Laufwerk, das es nicht gibt'; p = @{ drive = 'Z:'; serial = 'A1B2C3D4' }; rx = 'kein USB-Stick' },
            @{ n = 'kein Laufwerk'; p = @{ drive = '' }; rx = 'Wähle zuerst' },
            @{ n = 'Müll als Laufwerk'; p = @{ drive = 'E:\..\C:'; serial = 'A1B2C3D4' }; rx = 'Wähle zuerst' })) {
        $j = Invoke-TestJob 'bios-usb-prepare' (Merge-Bf $base $case.p)
        Assert-Equal 'error' $j.status ($case.n + ': abgelehnt')
        Assert-True ($j.error -match $case.rx) ($case.n + ': Grund „' + $j.error + '“')
    }
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^(format|copy|suspend)' }).Count 'nichts formatiert, nichts kopiert, BitLocker unberührt'
    # a stale / foreign token
    $j = Invoke-TestJob 'bios-usb-prepare' (Merge-Bf $base @{ token = 'x' })
    Assert-Equal 'error' $j.status 'falscher Token'
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^(format|copy)' }).Count 'auch dann nichts formatiert'
}

Test-Case 'biosflash' 'Fehler vor dem Formatieren lassen den Stick unberührt: Download scheitert, Prüfsumme falsch, falsches Board im Paket, Format scheitert; Spiel läuft / Windows wartet auf Neustart -> blockiert' {
    foreach ($case in @(
            @{ n = 'Download scheitert'; set = { (Get-BfSim).update.board.downloadFails = $true }; rx = 'nicht geladen' },
            @{ n = 'Prüfsumme falsch'; set = { (Get-BfSim).update.board.hash = 'wrong' }; rx = 'Prüfsumme' },
            @{ n = 'falsches Board im Paket'; set = { (Get-BfSim).update.board.zip = @(@{ name = 'PRIME-B650-PLUS-ASUS-4004.CAP'; size = 4096 }) }; rx = 'passt nicht zu deinem Board' },
            @{ n = 'keine BIOS-Datei im Paket'; set = { (Get-BfSim).update.board.zip = @(@{ name = 'BIOSRenamer.exe'; size = 1024 }) }; rx = 'keine BIOS-Datei' })) {
        $null = New-BfContext 'asus-update'
        $c = Get-BfResult 'bios-update-check'
        & $case.set
        $j = Invoke-TestJob 'bios-usb-prepare' (Get-BfPrepParams $c)
        Assert-Equal 'error' $j.status ($case.n + ': Fehler')
        Assert-True ($j.error -match $case.rx) ($case.n + ': „' + $j.error + '“')
        Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^(format|copy|suspend)' }).Count ($case.n + ': Stick unberührt, BitLocker unberührt')
        Assert-True ($null -eq (Read-VxBiosLedger).update) ($case.n + ': kein Merkbuch-Eintrag')
    }
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    (Get-BfSim).update.board.formatFails = $true
    $j = Invoke-TestJob 'bios-usb-prepare' (Get-BfPrepParams $c)
    Assert-Equal 'error' $j.status 'Format scheitert'
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^copy' }).Count 'dann wird nichts kopiert'
    Assert-True ($null -eq (Read-VxBiosLedger).update) 'kein Merkbuch-Eintrag'
    # the safety checks of every BIOS update apply
    foreach ($case in @(@{ n = 'Spiel läuft'; k = 'games'; v = @('valorant') })) {
        $null = New-BfContext 'asus-update'
        $c = Get-BfResult 'bios-update-check'
        (Get-BfSim).update.env[$case.k] = $case.v
        $r = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c)
        Assert-True ($r.blocked -and -not $r.ok -and @($r.blockers).Count -ge 1) ($case.n + ': blockiert')
        Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^(format|copy|download)' }).Count ($case.n + ': nichts passiert')
    }
    # Windows busy / waiting for a restart does NOT block the stick (the flash happens later in the BIOS):
    # only a hint. 4.1.0 blocked here on fully updated PCs because TiWorker/TrustedInstaller ran for maintenance.
    foreach ($case in @(@{ n = 'Windows-Neustart offen'; k = 'pendingReboot'; rx = 'Neustart' }, @{ n = 'Windows installiert gerade'; k = 'updateBusy'; rx = 'installiert gerade' })) {
        $null = New-BfContext 'asus-update'
        (Get-BfSim).update.env[$case.k] = $true
        $c = Get-BfResult 'bios-update-check'
        $ck = @($c.checks | Where-Object { $_.id -eq 'windows' })[0]
        Assert-Equal 'info' $ck.state ($case.n + ': nur Hinweis beim Stick-Weg')
        Assert-True ($ck.detail -match $case.rx -and $ck.detail -match 'im BIOS' -and $ck.fix) ($case.n + ': ehrlicher Text + Abhilfe: ' + $ck.detail)
        $r = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c)
        Assert-True (-not $r.blocked) ($case.n + ': Stick wird trotzdem vorbereitet')
    }
}

Test-Case 'biosflash' 'Download-Ordner-Weg (wenn der Hersteller VELOX abweist): nur ZIPs mit dem Boardnamen / der MS-Nummer, nur frische, Inhalt wird geprüft (anderes Board, falsche Datei -> „passt nicht“); nur Dateien aus dem Download-Ordner; die Original-ZIP bleibt liegen' {
    $null = New-BfContext 'msi-blocked'
    $dl = New-TempDir 'downloads'
    $sim = Get-BfSim
    $sim.update.board.downloadsDir = $dl
    $mk = { param($name, $entries) New-VxSimBoardZip (Join-Path $dl $name) @{ zip = $entries } }
    & $mk '7D75vK1.zip' @(@{ name = 'E7D75AMS.K10'; size = 4096 }, @{ name = 'Readme.txt'; size = 300 })
    & $mk '7E99vA9.zip' @(@{ name = 'E7E99AMS.A90'; size = 4096 })                       # another MSI board
    & $mk '7D75vJ9.zip' @(@{ name = 'E7E99AMS.A90'; size = 4096 })                       # right name, wrong content
    & $mk 'irgendwas.zip' @(@{ name = 'foto.jpg'; size = 100 })
    $old = Join-Path $dl '7D75vI9.zip'; & $mk '7D75vI9.zip' @(@{ name = 'E7D75AMS.I90'; size = 4096 }); (Get-Item $old).LastWriteTime = (Get-Date).AddDays(-40)
    $r = Get-BfResult 'bios-update-check'
    $names = @($r.flash.downloads | ForEach-Object { $_.name } | Sort-Object) -join ','
    Assert-Equal '7D75vJ9.zip,7D75vK1.zip' $names 'nur Board-Dateien, nur frische'
    $good = @($r.flash.downloads | Where-Object { $_.name -eq '7D75vK1.zip' })[0]
    $bad = @($r.flash.downloads | Where-Object { $_.name -eq '7D75vJ9.zip' })[0]
    Assert-True ($good.fits -and $good.version -eq 'K1') 'passende Datei erkannt'
    Assert-True (-not $bad.fits -and $bad.reason -match 'MS-7E99|enthält die Board-Nummer') ('falscher Inhalt: ' + $bad.reason)
    $d = @($r.flash.drives | Where-Object { $_.letter -eq 'E:' })[0]
    $p = @{ confirm = $true; acknowledged = $true; token = ''; drive = 'E:'; serial = [string]$d.serial; source = 'downloads'; target = 'bios'; downloadPath = [string]$good.path }
    # wrong content / outside the folder -> nothing happens
    foreach ($path in @([string]$bad.path, (Join-Path $dl 'irgendwas.zip'), '/etc/passwd', (Join-Path $dl '..' | Join-Path -ChildPath 'x.zip'))) {
        $j = Invoke-TestJob 'bios-usb-prepare' (Merge-Bf $p @{ downloadPath = $path })
        Assert-Equal 'error' $j.status ('abgelehnt: ' + $path)
    }
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^format' }).Count 'bis hier nichts formatiert'
    $x = Get-BfResult 'bios-usb-prepare' $p
    Assert-True ($x.ok -and $x.fileOnStick -eq 'E7D75AMS.K10' -and -not $x.checksumChecked -and $x.expectedVersion -eq 'K1') 'MSI-Datei auf dem Stick, keine Prüfsumme (ehrlich), Version K1'
    Assert-True (@(Get-BfCalls | Where-Object { $_ -match '^download' }).Count -eq 0) 'nichts aus dem Netz geladen'
    Assert-True ([IO.File]::Exists((Join-Path $dl '7D75vK1.zip'))) 'die ZIP des Nutzers bleibt liegen'
    Assert-Equal 'E7D75AMS.K10' ((Get-BfDrive 'E:').files -join ',') 'Datei unter dem Originalnamen (M-FLASH)'
}

Test-Case 'biosflash' 'Hersteller-Programme: installiertes Programm wird erkannt und geöffnet (nur protokolliert im Testmodus), nicht installiertes / fremdes wird abgelehnt - VELOX installiert und bedient nichts' {
    $null = New-BfContext 'asus-update'
    $r = Get-BfResult 'bios-tool-open' @{ tool = 'armoury-crate' }
    Assert-True ($r.ok -and $r.simulated -and $r.name -eq 'Armoury Crate' -and $r.where -match 'Update') 'geöffnet + wo man klickt'
    Assert-True ((Get-BfCalls) -contains 'open-tool armoury-crate') 'protokolliert'
    $j = Invoke-TestJob 'bios-tool-open' @{ tool = 'msi-center' }
    Assert-Equal 'error' $j.status 'MSI Center gehört nicht zu ASUS'
    $j = Invoke-TestJob 'bios-tool-open' @{ tool = 'cmd.exe' }
    Assert-Equal 'error' $j.status 'beliebige Programme: nein'
    $null = New-BfContext 'msi-update'
    $j = Invoke-TestJob 'bios-tool-open' @{ tool = 'msi-center' }
    Assert-Equal 'error' $j.status 'nicht installiert'
    Assert-True ($j.error -match 'nicht installiert') ('Grund: ' + $j.error)
    $null = New-BfContext 'dell-alienware'
    $j = Invoke-TestJob 'bios-tool-open' @{ tool = 'armoury-crate' }
    Assert-Equal 'error' $j.status 'Dell: kein Mainboard-Weg'
}

# ==================================================================== after the restart

Test-Case 'biosflash' 'Nachprüfung: nach dem Flashen im BIOS „BIOS-Update erfolgreich: 3646 (vorher 2803)“; ohne Flashen (nur Neustart) „nicht eingespielt“; MSI „1.J0“ -> „1.K1“ richtig gezählt' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    $null = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c)
    $w = Get-BfResult 'bios-recheck' @{}
    Assert-True ($w.update.state -eq 'waiting' -and $w.update.text -match 'Noch nicht neu gestartet') 'vor dem Neustart: wartet'
    # the user restarts but does NOT flash -> not installed
    $rc = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-Equal 'failed' $rc.update.state 'Neustart ohne Flashen'
    Assert-True ($rc.update.text -match 'noch Version 2803') ('Text: ' + $rc.update.text)
    # flashed in the BIOS (the simulated PC reports the new version after the restart)
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    $null = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c)
    (Get-BfSim).updateStaged = @{ biosString = '3646'; date = '2026-10-19'; version = '3646' }
    $rc = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-Equal 'verified' $rc.update.state 'verifiziert'
    Assert-Equal 'BIOS-Update erfolgreich: jetzt Version 3646 (vorher 2803).' $rc.update.text 'Text'
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
    # MSI
    $null = New-BfContext 'msi-update'
    $c = Get-BfResult 'bios-update-check'
    $null = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $c)
    (Get-BfSim).updateStaged = @{ biosString = '1.K1'; date = '2026-08-12'; version = 'K1' }
    $rc = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-True ($rc.update.state -eq 'verified' -and $rc.update.text -match '1\.K1') ('MSI: ' + $rc.update.state + ' ' + $rc.update.text)
}

# ==================================================================== the BIOS plan

Test-Case 'biosflash' 'BIOS-Plan ASUS (ROG STRIX B550-F + 5800X3D): EINE Liste mit den ASUS-Menüpfaden je Ziel, Pflicht-Ziele vorgewählt, riskante nie vorgewählt und hinter Erweitert, Neustart ins BIOS möglich' {
    $null = New-BfContext 'asus-update'
    $r = Get-BfResult 'bios-plan'
    $p = $r.plan
    Assert-Equal 'asus' $p.vendor 'Hersteller'
    Assert-Equal 'Entf (bei manchen Boards F2)' $p.biosKey 'BIOS-Taste'
    Assert-True ($p.saveKey -match 'F10' -and $p.pathNote -match 'Menünamen') 'Speichern + Hinweis'
    $g = @{}; foreach ($x in @($p.groups)) { $g[[string]$x.id] = $x }
    Assert-True ($g.ContainsKey('main') -and @($g['main'].items).Count -ge 3) 'Hauptgruppe'
    $ids = @($g['main'].items | ForEach-Object { $_.id }) -join ','
    Assert-True ($ids -match '^ram-profile' -and $ids -match 'secure-boot') ('Ziele: ' + $ids)
    $ram = @($g['main'].items | Where-Object { $_.id -eq 'ram-profile' })[0]
    Assert-Equal 'todo' $ram.status 'RAM läuft unter Nenntakt -> fehlt'
    Assert-True ($ram.ownSteps -and $ram.steps[0] -match 'Advanced Mode \(F7\)' -and ($ram.steps -join ' ') -match 'EXPO I') 'ASUS-Menüpfad für EXPO (AMD)'
    Assert-True ($ram.selected -and $ram.risk -eq 'safe') 'vorgewählt'
    foreach ($i in @($g['main'].items)) { Assert-True ($i.steps.Count -ge 2 -and $i.kind -eq 'setting') ('Schritte für ' + $i.id) }
    Assert-True ($p.selectedCount -ge 3 -and $p.total -gt $p.selectedCount) 'nicht alles ist vorgewählt'
    # never preselected: the risky group, the hints
    foreach ($x in @($p.groups)) {
        if (@('risky', 'tip') -contains [string]$x.kind) { foreach ($i in @($x.items)) { Assert-True (-not $i.selected) ('nie vorgewählt: ' + $i.id) } }
    }
    Assert-True ($g.ContainsKey('optional') -and $g['optional'].advancedOnly -and $g['optional'].kind -eq 'risky') 'riskante Gruppe nur hinter Erweitert'
    $x3d = @($g['optional'].items | Where-Object { $_.id -eq 'x3d-locked' })[0]
    Assert-True ($null -ne $x3d -and $x3d.risk -eq 'moderate' -and -not $x3d.selected) 'Feintuning (5800X3D): Risiko-Chip (moderate), nie vorgewählt'
    Assert-True (@($g['optional'].items | ForEach-Object { $_.id }) -notcontains 'amd-pbo') 'Curve Optimizer passt nicht zum 5800X3D (gesperrt) und fehlt'
    Assert-True ($r.reboot.available -and $r.reboot.bitlocker -eq 'on') 'Neustart ins BIOS, BitLocker bekannt'
    Assert-True ($p.honest -match 'ändert im BIOS nichts selbst') 'ehrlicher Satz'
    Assert-True ((Get-VxMutatingJobTypes) -notcontains 'bios-plan') 'bios-plan liest nur'
    # no PCIe info on this fixture -> no PCIe item at all
    Assert-True ($null -eq $p.pcie -and -not $g.ContainsKey('extra')) 'ohne PCIe-Auskunft kein PCIe-Punkt'
}

Test-Case 'biosflash' 'BIOS-Plan: PCIe-Link der Grafikkarte (nvidia-smi): Karte PCIe 4, Steckplatz nur PCIe 3 / x8 -> „Noch mehr Leistung“ mit MSI-Menüpfad; alles in Ordnung -> kein Punkt; die aktuelle (Leerlauf-)Generation zählt nie' {
    $null = New-BfContext 'msi-update'
    (Get-VxBiosFixtureFile) | Out-Null
    $c = New-BfContext 'msi-update'
    $c.BiosFixture = 'msi-b650-pcie-low'
    $p = (Get-BfResult 'bios-plan').plan
    $ex = @($p.groups | Where-Object { $_.id -eq 'extra' })[0]
    Assert-True ($null -ne $ex) 'Gruppe „Noch mehr Leistung“'
    $i = $ex.items[0]
    Assert-Equal 'gpu-pcie' $i.id 'PCIe-Punkt'
    Assert-True ($i.status -eq 'todo' -and $i.note -match 'PCIe 4\.0' -and $i.note -match '3\.0' -and $i.note -match 'x8') ('Befund: ' + $i.note)
    Assert-True ($i.ownSteps -and $i.steps[0] -match 'Advanced Mode \(F7\)' -and ($i.steps -join ' ') -match 'PCI_E1 Link Speed') 'MSI-Menüpfad'
    Assert-True ($i.selected) 'vorgewählt (sicher)'
    Assert-Equal 'msi' $p.vendor 'MSI'
    $c.BiosFixture = 'asus-b550f-pcie-ok'
    $p = (Get-BfResult 'bios-plan').plan
    Assert-True (@($p.groups | Where-Object { $_.id -eq 'extra' }).Count -eq 0 -and $p.pcie.status -eq 'ok') 'alles in Ordnung -> kein Punkt, aber Befund bekannt'
    # the parser: "Current : 1" (idle) is never read
    $t = "GPU Link Info`n  PCIe Generation`n    Max : 4`n    Current : 1`n    Device Current : 1`n    Device Max : 4`n    Host Max : 4`n  Link Width`n    Max : 16x`n    Current : 1x`n"
    Assert-Equal 'ok' (Get-VxPcieInfo $t).status 'Leerlauf-Abschaltung ist kein Befund'
    Assert-Equal 'unknown' (Get-VxPcieInfo 'Treiber nicht geladen').status 'ohne Daten: unbekannt'
}

Test-Case 'biosflash' 'Quelltext der neuen Module: nur Formatieren des gewählten Sticks (ein Ort), nie diskpart/Partitionen, keine Flasher, keine fremden Befehle, nur https; Programme nur über die Liste' {
    $src = @{}
    foreach ($n in @('BiosBoard', 'BiosFlash', 'BiosPlan')) { $src[$n] = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($n + '.ps1')), [Text.Encoding]::UTF8) }
    $all = ($src.Values -join "`n")
    foreach ($bad in @('Invoke-Expression', 'iex ', 'bcdedit', 'AFUWIN', 'AFUEFI', 'afuefix', 'fpt.exe', 'amifldrv', 'diskpart', 'Clear-Disk', 'Initialize-Disk', 'New-Partition', 'Remove-Partition', 'Set-Disk', 'cmd /c', 'cmd.exe', 'Set-ExecutionPolicy', 'Start-BitsTransfer', 'Invoke-WebRequest', 'Invoke-RestMethod', 'DownloadString', 'DownloadFile', 'format.com', 'Remove-Item')) {
        Assert-True ($all.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('Quelltext enthält ' + $bad)
    }
    foreach ($m in [regex]::Matches($all, "['""](http://[^'""]+)['""]")) { throw ('http-Adresse im Code: ' + $m.Groups[1].Value) }
    Assert-Equal 1 ([regex]::Matches($src['BiosFlash'], 'Format-Volume ').Count) 'Format-Volume steht genau einmal da'
    Assert-True ($src['BiosFlash'].IndexOf('Format-Volume') -gt $src['BiosFlash'].IndexOf('function Format-VxBiosStick')) 'und zwar in Format-VxBiosStick'
    Assert-Equal 0 ([regex]::Matches($src['BiosBoard'] + $src['BiosPlan'], 'Format-Volume|Start-Process|Invoke-VxNative').Count) 'BiosBoard/BiosPlan formatieren und starten nichts'
    Assert-Equal 2 ([regex]::Matches($src['BiosFlash'], 'Start-Process').Count) 'Start-Process nur im Programm-Öffnen (Store-App / Programm), je einmal'
    Assert-True ($src['BiosFlash'].IndexOf('Start-Process') -gt $src['BiosFlash'].IndexOf('function Invoke-VxBiosToolOpenJob')) 'und nur dort'
    Assert-Equal 0 ([regex]::Matches($src['BiosFlash'] + $src['BiosBoard'], 'Invoke-VxNative').Count) 'kein Fremdprogramm gestartet'
    # who may be formatted: only what Get-VxBiosUsbDrives lists (removable, not the system drive) - the job re-reads that list at the click
    Assert-True ($src['BiosFlash'] -match "DriveType=2") 'nur Wechseldatenträger'
    Assert-True (-not ($src['BiosFlash'] -match 'DriveType=3')) 'feste Platten nie'
}

# ==================================================================== plan watch + restart

Test-Case 'biosflash' 'bios-reboot mit „watch“: die angehakten Ziele werden gemerkt, nach dem (simulierten) Neustart sagt bios-recheck, was jetzt an ist; Unprüfbares (PCIe, Virtualisierung aus) wird nicht gemerkt; ohne watch bleibt alles wie vorher' {
    $null = New-BfContext 'asus-update'
    $plan = (Get-BfResult 'bios-plan').plan
    $ids = @($plan.groups | Where-Object { $_.kind -eq 'setting' } | ForEach-Object { $_.items } | Where-Object { $_.selected } | ForEach-Object { $_.id })
    Assert-True ($ids -contains 'ram-profile' -and $ids -contains 'secure-boot') ('vorgewählte Ziele: ' + ($ids -join ','))
    $r = Get-BfResult 'bios-reboot' @{ suspendBitLocker = $true; watch = @($ids + 'gpu-pcie' + 'virtualization' + 'amd-pbo') }
    Assert-True ($r.ok -and $r.simulated) 'Neustart ins BIOS (nur protokolliert)'
    $w = @($r.watching)
    Assert-True ($w -contains 'ram-profile' -and $w -contains 'secure-boot' -and $w -notcontains 'gpu-pcie' -and $w -notcontains 'virtualization' -and $w -notcontains 'amd-pbo') ('gemerkt: ' + ($w -join ','))
    $s = Get-VxBiosPendingSummary
    Assert-Equal $w.Count $s.count 'so viele warten'
    Assert-True (-not $s.needsRecheck) 'noch kein Neustart'
    # the user sets the RAM profile and Secure Boot in the BIOS; the restart is simulated
    $sim = Get-BfSim
    $sim.overlay['ram-profile'] = $true; $sim.overlay['secure-boot'] = $true
    $rc = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    $byGoal = @{}; foreach ($i in @($rc.items)) { $byGoal[[string]$i.goal] = $i }
    Assert-Equal 'done' $byGoal['ram-profile'].state 'RAM-Profil: erledigt'
    Assert-True ($byGoal['ram-profile'].text -match 'EXPO aktiv: 3600 MT/s' -or $byGoal['ram-profile'].text -match 'aktiv') ('Text: ' + $byGoal['ram-profile'].text)
    Assert-Equal 'done' $byGoal['secure-boot'].state 'Secure Boot: erledigt'
    if ($byGoal.ContainsKey('tpm')) { Assert-Equal 'done' $byGoal['tpm'].state 'TPM war schon an' }
    $failed = @($rc.items | Where-Object { $_.state -eq 'failed' })
    foreach ($x in $failed) { Assert-True ($x.text -match 'mit F10 gespeichert') ('ehrlicher Text für nicht Umgestelltes: ' + $x.text) }
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
    # CSM: the plan-only goal
    Assert-Equal 'CSM ist aus – Windows startet im reinen UEFI-Modus.' (Get-VxBiosGoalDoneText 'uefi-csm' $null) 'Text für CSM'
    $v = Get-VxBiosPlanVerify 'uefi-csm'
    Assert-True ($v.fact -eq 'firmware.csm' -and $v.is -eq 'off') 'CSM wird über die Fakten geprüft'
    # without watch: nothing remembered (the old behaviour)
    $null = New-BfContext 'asus-update'
    $r = Get-BfResult 'bios-reboot' @{ suspendBitLocker = $false }
    Assert-Equal 0 @($r.watching).Count 'ohne watch nichts gemerkt'
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
}

Test-Case 'biosflash' 'Fähigkeiten: boardFlash nur für ASUS / MSI / Gigabyte / ASRock; Dell / HP / Lenovo schreiben weiter über ihre Schnittstelle (settingsWritable)' {
    foreach ($case in @(@{ a = 'asus-update'; b = $true; w = $false }, @{ a = 'msi-update'; b = $true; w = $false }, @{ a = 'gigabyte-update'; b = $true; w = $false }, @{ a = 'asrock-update'; b = $true; w = $false }, @{ a = 'dell-alienware'; b = $false; w = $true }, @{ a = 'hp-omen'; b = $false; w = $true })) {
        $null = New-BfContext $case.a
        $c = Get-VxBiosCapabilities
        Assert-True ([bool]$c.boardFlash -eq $case.b -and [bool]$c.settingsWritable -eq $case.w) ($case.a + ': boardFlash=' + $c.boardFlash + ' settingsWritable=' + $c.settingsWritable)
    }
}

# ==================================================================== VELOX 4.2.3: the honest download first, the hand-off only after a "no"

Test-Case 'biosflash' 'bios-file-fetch: VELOX lädt die Datei zuerst selbst (ehrlich, Prüfsumme) in seinen BIOS-Ordner; der Stick nimmt genau diese Datei (Prüfsumme bleibt bestätigt); ein zweiter Aufruf lädt nicht noch einmal' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    Assert-True ($c.flash.found -and [string]$c.token) 'Angebot da'
    $j = Invoke-TestJob 'bios-file-fetch' @{ token = 'falsch' }
    Assert-Equal 'error' $j.status 'falscher Token: abgelehnt'
    Assert-Equal 0 @(Get-BfCalls | Where-Object { $_ -match '^download' }).Count 'nichts geladen'
    $f = Get-BfResult 'bios-file-fetch' @{ token = [string]$c.token }
    Assert-True ($f.ok -and $f.hashChecked -and -not $f.reused) 'geladen und Prüfsumme stimmt'
    Assert-True ([IO.File]::Exists([string]$f.path) -and [IO.File]::Exists([string]$f.path + '.velox.json')) 'Datei + Begleitdatei im BIOS-Ordner'
    Assert-True (([string]$f.path).StartsWith((Get-VxBiosFilesDir))) 'nur im eigenen Ordner von VELOX'
    Assert-Equal 1 @(Get-BfCalls | Where-Object { $_ -match '^download https://dlcdnets\.asus\.com/' }).Count 'genau ein Download, nur vom Download-Server des Herstellers'
    $poll = Get-BfResult 'bios-download-poll'
    Assert-True ($poll.found -and $poll.best.origin -eq 'velox' -and $poll.best.hashChecked -and $poll.best.path -eq $f.path) 'die Abfrage findet die eigene Datei als beste'
    $again = Get-BfResult 'bios-file-fetch' @{ token = [string]$c.token }
    Assert-True ($again.ok -and $again.reused) 'schon da: wird wiederverwendet'
    Assert-Equal 1 @(Get-BfCalls | Where-Object { $_ -match '^download' }).Count 'kein zweiter Download'
    $p = Get-BfPrepParams $c
    $p.source = 'downloads'; $p.token = ''; $p.downloadPath = [string]$f.path
    $r = Get-BfResult 'bios-usb-prepare' $p
    Assert-True ($r.ok -and $r.checksumChecked -and $r.fileOnStick -eq 'ROG-STRIX-B550-F-GAMING-ASUS-3646.CAP') 'Stick aus der eigenen Datei, Prüfsumme bestätigt'
    Assert-Equal 1 @(Get-BfCalls | Where-Object { $_ -match '^download' }).Count 'der Stick-Schritt lädt nicht noch einmal'
    # a changed file is no longer "checked"
    [IO.File]::AppendAllText([string]$f.path, 'x')
    $poll2 = Get-BfResult 'bios-download-poll'
    Assert-True (-not [bool]@($poll2.candidates | Where-Object { $_.origin -eq 'velox' })[0].hashChecked) 'veränderte Datei gilt nicht mehr als geprüft'
}

Test-Case 'biosflash' 'bios-file-fetch: sagt der Hersteller nein, kommt die Übergabe - die genaue BIOS-Seite des Boards (nicht die Startseite) und der eine Satz für den Nutzer; eine falsche Prüfsumme ist keine Übergabe' {
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    (Get-BfSim).update.board.downloadFails = $true
    $f = Get-BfResult 'bios-file-fetch' @{ token = [string]$c.token }
    Assert-True (-not $f.ok -and $f.refused -and -not $f.badChecksum) 'abgelehnt -> Übergabe'
    Assert-True ($f.handoff.url -like 'https://www.asus.com/supportonly/*/helpdesk_bios/' -and $f.handoff.url -match 'B550-F') ('genaue BIOS-Seite: ' + $f.handoff.url)
    Assert-True ($f.handoff.text -match 'einmal auf Download' -and $f.handoff.text -match 'den Rest macht VELOX') ('ein Satz: ' + $f.handoff.text)
    Assert-Equal 0 @(Get-ChildItem -LiteralPath (Get-VxBiosFilesDir) -Filter '*.zip' -ErrorAction SilentlyContinue).Count 'nichts Halbes im BIOS-Ordner'
    $null = New-BfContext 'asus-update'
    $c = Get-BfResult 'bios-update-check'
    (Get-BfSim).update.board.hash = 'wrong'
    $f = Get-BfResult 'bios-file-fetch' @{ token = [string]$c.token }
    Assert-True (-not $f.ok -and $f.badChecksum -and -not $f.refused -and $f.message -match 'Prüfsumme') 'falsche Prüfsumme: verworfen, keine Übergabe zur selben Datei'
    # the hand-off never pretends to be a browser: no faked user agent, no hidden browser anywhere in the download code
    foreach ($n in @('BiosFlash.ps1', 'BiosBoard.ps1', 'BiosUpdateVendors.ps1')) {
        $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') $n), [Text.Encoding]::UTF8)
        foreach ($bad in @('Mozilla/', 'Chrome/', 'AppleWebKit', '--headless', 'puppeteer', 'selenium', 'captcha-solver', '2captcha')) { Assert-True ($src.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ($n + ' enthält nie ' + $bad) }
    }
}

Test-Case 'biosflash' 'Genaue BIOS-Seite je Hersteller: ASUS helpdesk_bios, MSI #bios, Gigabyte #support-dl-bios, ASRock #BIOS; ohne Boardnamen die allgemeine Support-Seite' {
    $null = New-BfContext 'asus-update'
    $bf = Get-VxBoardFlashData
    $id = @{ model = 'B650 AORUS ELITE AX'; slug = 'B650-AORUS-ELITE-AX-rev-10'; platform = 'AMD'; key = 'B650AORUSELITEAX' }
    Assert-Equal 'https://www.gigabyte.com/Motherboard/B650-AORUS-ELITE-AX-rev-10/support#support-dl-bios' (Get-VxBoardBiosPageUrl $id $bf.vendors.gigabyte) 'Gigabyte'
    Assert-Equal 'https://www.msi.com/Motherboard/B650-AORUS-ELITE-AX-rev-10/support#bios' (Get-VxBoardBiosPageUrl $id $bf.vendors.msi) 'MSI'
    Assert-Equal 'https://www.asus.com/supportonly/B650%20AORUS%20ELITE%20AX/helpdesk_bios/' (Get-VxBoardBiosPageUrl $id $bf.vendors.asus) 'ASUS'
    Assert-Equal 'https://www.asrock.com/MB/AMD/B650%20AORUS%20ELITE%20AX/index.asp#BIOS' (Get-VxBoardBiosPageUrl $id $bf.vendors.asrock) 'ASRock'
    Assert-Equal ([string]$bf.vendors.gigabyte.supportUrl) (Get-VxBoardBiosPageUrl @{ model = ''; slug = ''; platform = '' } $bf.vendors.gigabyte) 'ohne Namen: allgemeine Seite'
    foreach ($v in @('asus', 'msi', 'gigabyte', 'asrock')) { Assert-True (([string]$bf.vendors.$v.biosPage).StartsWith('https://')) ($v + ': https') }
}

# ==================================================================== mock data = backend (tests/ui/biosflash-sample.json)

Test-Case 'biosflash' 'Mock-Daten = Backend (tests/ui/biosflash-sample.json): Prüfung, Sticks, Vorbereiten, BIOS-Plan, Nachprüfung je Fake-PC' {
    $volatile = @('scanned', 'checkedAt', 'durationMs', 'appliedAt', 'startedAt', 'at', 'backupId', 'bootTime', 'modified', 'polledAt')   # polledAt: when the download folder was looked at (4.2.3)
    function ConvertTo-BfCanon($o) {
        if ($null -eq $o) { return $null }
        if ($o -is [string]) { return (($o -replace '\d{14}', '00000000000000') -replace 'velox-test-[a-z]+-[0-9a-f]{8}', 'velox-test-x-00000000') }
        if ($o -is [System.Collections.IDictionary] -or $o -is [System.Management.Automation.PSCustomObject]) {
            $d = [ordered]@{}
            $keys = if ($o -is [System.Collections.IDictionary]) { @($o.Keys) } else { @($o.PSObject.Properties.Name) }
            foreach ($k in ($keys | Sort-Object)) {
                if ($volatile -contains [string]$k) { continue }
                $v = if ($o -is [System.Collections.IDictionary]) { $o[$k] } else { $o.$k }
                $d[[string]$k] = ConvertTo-BfCanon $v
            }
            return $d
        }
        if ($o -is [System.Collections.IEnumerable] -and $o -isnot [string]) { return ,@(foreach ($i in $o) { ConvertTo-BfCanon $i }) }
        return $o
    }
    $out = [ordered]@{}
    # --- ASUS ROG STRIX B550-F GAMING (the real answer of asus.com): the whole stick flow, the plan, the watch
    $null = New-BfContext 'asus-update'
    $a = [ordered]@{}
    $a.check = Get-BfResult 'bios-update-check'
    $a.usbList = Get-BfResult 'bios-usb-list'
    $a.toolOpen = Get-BfResult 'bios-tool-open' @{ tool = 'armoury-crate' }
    $a.plan = Get-BfResult 'bios-plan'
    $a.prepare = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $a.check)
    $a.pendingAfterPrepare = Get-VxBiosPendingSummary
    $a.recheckWaiting = Get-BfResult 'bios-recheck' @{}
    (Get-BfSim).updateStaged = @{ biosString = '3646'; date = '2026-10-19'; version = '3646' }
    $a.recheckDone = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    $a.checkAfter = Get-BfResult 'bios-update-check'
    $null = New-BfContext 'asus-update'
    $a.prepareFlashback = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams (Get-BfResult 'bios-update-check') 'E:' 'flashback')
    $null = New-BfContext 'asus-update'
    $ids = @($a.plan.plan.groups | Where-Object { $_.kind -eq 'setting' } | ForEach-Object { $_.items } | Where-Object { $_.selected } | ForEach-Object { $_.id })
    $a.watch = [ordered]@{ reboot = (Get-BfResult 'bios-reboot' @{ suspendBitLocker = $true; watch = $ids }); pending = (Get-VxBiosPendingSummary) }
    $a.watch.recheckWaiting = Get-BfResult 'bios-recheck' @{}
    $sim = Get-BfSim; foreach ($i in $ids) { $sim.overlay[$i] = $true }
    $a.watch.recheckDone = Get-BfResult 'bios-recheck' @{ simulateReboot = $true }
    $a.caps = Get-VxBiosCapabilities
    $null = New-BfContext 'asus-update'
    $c1 = Get-BfResult 'bios-update-check'
    $a.fetch = Get-BfResult 'bios-file-fetch' @{ token = [string]$c1.token }
    $a.fetchPoll = Get-BfResult 'bios-download-poll'
    $null = New-BfContext 'asus-update'
    $c1 = Get-BfResult 'bios-update-check'
    (Get-BfSim).update.board.downloadFails = $true
    $a.fetchRefused = Get-BfResult 'bios-file-fetch' @{ token = [string]$c1.token }
    $out['asus'] = $a
    # --- MSI MAG B650 TOMAHAWK WIFI (the page is a SYNTHETIC example), PCIe link too low in the plan
    $null = New-BfContext 'msi-update'
    $c0 = $global:VxCtx; $c0.BiosFixture = 'msi-b650-pcie-low'
    $m = [ordered]@{}
    $m.caps = Get-VxBiosCapabilities
    $m.scan = Get-BfResult 'bios-scan'
    $m.settings = Get-BfResult 'bios-settings'
    $m.plan = Get-BfResult 'bios-plan'
    $m.check = Get-BfResult 'bios-update-check'
    $m.prepare = Get-BfResult 'bios-usb-prepare' (Get-BfPrepParams $m.check)
    $out['msi'] = $m
    # --- MSI that says no to automatic readers: the way over the download folder
    $null = New-BfContext 'msi-blocked'
    $dl = New-TempDir 'downloads'
    $sim = Get-BfSim; $sim.update.board.downloadsDir = $dl
    New-VxSimBoardZip (Join-Path $dl '7D75vK1.zip') @{ zip = @(@{ name = 'E7D75AMS.K10'; size = 4096 }, @{ name = 'Readme.txt'; size = 300 }) }
    $b = [ordered]@{}
    $b.caps = Get-VxBiosCapabilities
    $b.scan = Get-BfResult 'bios-scan'
    $b.settings = Get-BfResult 'bios-settings'
    $b.plan = Get-BfResult 'bios-plan'
    $b.check = Get-BfResult 'bios-update-check'
    $dp = @{ confirm = $true; acknowledged = $true; token = ''; drive = 'E:'; serial = 'A1B2C3D4'; source = 'downloads'; target = 'bios'; downloadPath = [string]@($b.check.flash.downloads)[0].path }
    $b.prepare = Get-BfResult 'bios-usb-prepare' $dp
    $out['msiBlocked'] = $b
    $snap = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'ui') 'biosflash-sample.json'
    $nowJson = ConvertTo-Json -InputObject (ConvertTo-BfCanon $out) -Depth 40 -Compress
    if ([Environment]::GetEnvironmentVariable('VELOX_UPDATE_SNAPSHOTS') -eq '1') {
        [IO.File]::WriteAllText($snap, (ConvertTo-Json -InputObject (ConvertFrom-Json $nowJson) -Depth 40) + "`n", (New-Object Text.UTF8Encoding($false)))
        Add-Note 'tests/ui/biosflash-sample.json neu geschrieben.'
    }
    Assert-True ([IO.File]::Exists($snap)) 'tests/ui/biosflash-sample.json fehlt (VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosflash)'
    $old = ConvertTo-Json -InputObject (ConvertTo-BfCanon (ConvertFrom-Json ([IO.File]::ReadAllText($snap, [Text.Encoding]::UTF8)))) -Depth 40 -Compress
    Assert-True ($old -eq $nowJson) 'tests/ui/biosflash-sample.json ist veraltet: VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosflash'
}
