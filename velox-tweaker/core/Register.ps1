# VELOX - core/Register.ps1
# Fähigkeiten-Register (VELOX 4, docs/V4-ARCHITECTURE.md section 2): data/register.json says which backend module
# and which page own a capability, its job types and routes. The UI builds its navigation from it (bootstrap.register),
# tests/Register.Tests.ps1 and tests/ui/register-test.mjs check the code against it.
#
#   Get-VxRegister            the whole file (cached per process)
#   Get-VxRegisterDto         what the UI needs: hubs (pages with their 'advanced' flag), aliases, catalog homes
#   Get-VxRegisterProblems    structural errors of the file itself (empty = fine)
#   Get-VxJobCapability       job type -> capability id ('' when unknown)
# Only function definitions.

function Get-VxRegisterFile {
    $ctx = $global:VxCtx
    $f = [IO.Path]::Combine([string]$ctx.DataDir, 'register.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'register.json') }
    return $f
}

function Get-VxRegister {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('Register') -and $null -ne $ctx.Register) { return $ctx.Register }
    $f = Get-VxRegisterFile
    if (-not [IO.File]::Exists($f)) { throw 'data/register.json fehlt.' }
    $r = Read-VxJsonFile $f
    $ctx.Register = $r
    return $r
}

# The part of the register the UI builds its navigation from.
function Get-VxRegisterDto {
    $r = Get-VxRegister
    $hubs = New-Object System.Collections.ArrayList
    foreach ($h in @($r.hubs)) {
        $pages = New-Object System.Collections.ArrayList
        foreach ($p in @($h.pages)) {
            [void]$pages.Add([ordered]@{ id = [string]$p.id; label = [string]$p.label; advanced = [bool](Get-VxProp $p 'advanced' $false); deep = [bool](Get-VxProp $p 'deep' $false) })
        }
        [void]$hubs.Add([ordered]@{
                id = [string]$h.id; label = [string]$h.label; icon = [string]$h.icon; foot = [bool](Get-VxProp $h 'foot' $false)
                pages = $pages.ToArray()
            })
    }
    $aliases = [ordered]@{}
    $al = Get-VxProp $r 'aliases'
    if ($null -ne $al) { foreach ($p in $al.PSObject.Properties) { $aliases[[string]$p.Name] = [string]$p.Value } }
    $homes = [ordered]@{}
    $cat = Get-VxProp $r 'catalog'
    $hm = Get-VxProp $cat 'homes'
    if ($null -ne $hm) { foreach ($p in $hm.PSObject.Properties) { $homes[[string]$p.Name] = [string]$p.Value } }
    return [ordered]@{
        version = [int](Get-VxProp $r 'version' 1); hubs = $hubs.ToArray(); aliases = $aliases
        catalog = [ordered]@{ default = [string](Get-VxProp $cat 'default' 'tweaks'); homes = $homes }
    }
}

function Get-VxRegisterPageIds {
    $ids = New-Object System.Collections.ArrayList
    foreach ($h in @((Get-VxRegister).hubs)) { foreach ($p in @($h.pages)) { [void]$ids.Add([string]$p.id) } }
    return $ids.ToArray()
}

function Get-VxJobCapability([string]$Type) {
    foreach ($c in @((Get-VxRegister).capabilities)) {
        if (@(@($c.jobs) | ForEach-Object { [string]$_ }) -contains $Type) { return [string]$c.id }
    }
    return ''
}

# Structural rules of the register itself. Every rule that fails is one German sentence.
function Get-VxRegisterProblems($Register = $null) {
    $r = $Register
    if ($null -eq $r) { $r = Get-VxRegister }
    $out = New-Object System.Collections.Generic.List[string]
    $pageHub = @{}
    $hubIds = @{}
    foreach ($h in @($r.hubs)) {
        $hid = [string]$h.id
        if ($hubIds.ContainsKey($hid)) { $out.Add("Bereich '$hid' steht zweimal im Register.") }
        $hubIds[$hid] = $true
        if (-not [string]$h.label -or -not [string]$h.icon) { $out.Add("Bereich '$hid' braucht label und icon.") }
        if (@($h.pages).Count -eq 0) { $out.Add("Bereich '$hid' hat keine Seite.") }
        $simple = 0
        $seenAdvanced = $false
        foreach ($p in @($h.pages)) {
            $id = [string]$p.id
            if ($pageHub.ContainsKey($id)) { $out.Add("Seite '$id' steht in zwei Bereichen ('$($pageHub[$id])' und '$hid').") }
            $pageHub[$id] = $hid
            if (-not [string]$p.label) { $out.Add("Seite '$id' braucht ein label.") }
            if ([bool](Get-VxProp $p 'advanced' $false)) { $seenAdvanced = $true }
            else {
                $simple++
                if ($seenAdvanced) { $out.Add("Bereich '$hid': die Seite '$id' steht hinter einem Erweitert-Reiter - einfache Reiter kommen zuerst.") }
            }
        }
        if ($simple -eq 0) { $out.Add("Bereich '$hid' hat keine einfache Seite - jeder Bereich öffnet ohne 'Erweitert'.") }
        if ($simple -gt 3) { $out.Add("Bereich '$hid' zeigt ohne 'Erweitert' $simple Reiter - höchstens 3.") }
    }
    $navHubs = @(@($r.hubs) | Where-Object { -not [bool](Get-VxProp $_ 'foot' $false) })
    # 8 since VELOX 4.2.3: the owner asked for BIOS as an area of its own ("am besten einen eigenen Tab oder eine Kategorie für den BIOS-Optimierer")
    if ($navHubs.Count -gt 8) { $out.Add("Die Seitenleiste hat $($navHubs.Count) Bereiche - höchstens 8 (plus Einstellungen unten).") }
    $al = Get-VxProp $r 'aliases'
    if ($null -ne $al) {
        foreach ($p in $al.PSObject.Properties) {
            if (-not $pageHub.ContainsKey([string]$p.Value)) { $out.Add("Alias '$($p.Name)' zeigt auf die unbekannte Seite '$($p.Value)'.") }
            if ($pageHub.ContainsKey([string]$p.Name)) { $out.Add("Alias '$($p.Name)' heißt wie eine Seite.") }
        }
    }
    $overlays = @{}
    foreach ($o in @(Get-VxProp $r 'overlays' @())) { $overlays[[string]$o.id] = $true }
    $jobOwner = @{}
    $routeOwner = @{}
    $capIds = @{}
    foreach ($c in @($r.capabilities)) {
        $cid = [string]$c.id
        if ($capIds.ContainsKey($cid)) { $out.Add("Fähigkeit '$cid' steht zweimal im Register.") }
        $capIds[$cid] = $true
        if (-not [string]$c.name) { $out.Add("Fähigkeit '$cid' hat keinen Namen.") }
        if (@($c.modules).Count -eq 0) { $out.Add("Fähigkeit '$cid' hat kein Backend-Modul als Besitzer.") }
        $page = [string]$c.page
        if (-not $page) { $out.Add("Fähigkeit '$cid' hat keine Seite als Besitzer.") }
        elseif ($page -eq 'shell') { $null = $page }
        elseif ($page.StartsWith('service:')) { $null = $page }
        elseif ($page.StartsWith('overlay:')) { if (-not $overlays.ContainsKey($page.Substring(8))) { $out.Add("Fähigkeit '$cid': unbekannte Ebene '$page'.") } }
        elseif (-not $pageHub.ContainsKey($page)) { $out.Add("Fähigkeit '$cid' gehört der unbekannten Seite '$page'.") }
        foreach ($j in @($c.jobs)) {
            $jt = [string]$j
            if ($jobOwner.ContainsKey($jt)) { $out.Add("Job-Typ '$jt' gehört zwei Fähigkeiten ('$($jobOwner[$jt])' und '$cid').") }
            $jobOwner[$jt] = $cid
        }
        foreach ($rt in @($c.routes)) {
            $x = [string]$rt
            if ($routeOwner.ContainsKey($x)) { $out.Add("Route '$x' gehört zwei Fähigkeiten ('$($routeOwner[$x])' und '$cid').") }
            $routeOwner[$x] = $cid
        }
        foreach ($pr in @(Get-VxProp $c 'primitives' @())) { if (@(@($c.jobs) | ForEach-Object { [string]$_ }) -notcontains [string]$pr) { $out.Add("Fähigkeit '$cid': Baustein '$pr' ist kein Job dieser Fähigkeit.") } }
    }
    $inf = Get-VxProp $r 'infrastructure'
    foreach ($rt in @(Get-VxProp $inf 'routes' @())) {
        if ($routeOwner.ContainsKey([string]$rt)) { $out.Add("Route '$rt' steht in der Infrastruktur UND bei '$($routeOwner[[string]$rt])'.") }
    }
    # every page owns at least one capability or is declared as a pure view of one
    foreach ($id in @($pageHub.Keys)) {
        $owns = @(@($r.capabilities) | Where-Object { [string]$_.page -eq $id })
        if ($owns.Count -eq 0) { $out.Add("Seite '$id' besitzt keine Fähigkeit - eine Seite ohne eigene Aufgabe ist eine Doppelung.") }
    }
    return $out.ToArray()
}
