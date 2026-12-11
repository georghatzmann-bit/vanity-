# VELOX - core/Network.ps1
# Netzwerk-Optimierer (VELOX 3). Reads the network (adapters, DNS, MTU, TCP auto-tuning), runs the
# guided test (ping/jitter/loss, bufferbloat, DNS speed via core/LabNet.ps1), turns the findings into
# a plan of safe, journalled changes, applies them (catalog tweaks + the journal op "netcfg" for the
# things a catalog tweak cannot express: DNS per adapter, MTU, DSCP policy, hosts, auto-tuning) and
# re-tests with an honest before/after. Every change is revertible; the opt-in reset says what it
# cannot undo. Only function definitions. Texts and thresholds: data/network/network.json.

# ================================================================== data

function Get-VxNetData {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('NetData') -and $null -ne $ctx.NetData) { return $ctx.NetData }
    $f = [IO.Path]::Combine([IO.Path]::Combine($ctx.DataDir, 'network'), 'network.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine($ctx.AppRoot, 'data'), 'network'), 'network.json') }
    if (-not [IO.File]::Exists($f)) { throw 'data/network/network.json fehlt.' }
    $d = Read-VxJsonFile $f
    $ctx.NetData = $d
    return $d
}

function Get-VxNetSimData {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('NetSimData') -and $null -ne $ctx.NetSimData) { return $ctx.NetSimData }
    $f = [IO.Path]::Combine([IO.Path]::Combine($ctx.DataDir, 'network'), 'sim.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine($ctx.AppRoot, 'data'), 'network'), 'sim.json') }
    if (-not [IO.File]::Exists($f)) { throw 'data/network/sim.json fehlt.' }
    $d = Read-VxJsonFile $f
    $ctx.NetSimData = $d
    return $d
}

# The overlay of the simulated network (what VELOX "changed" in Testmodus).
function Get-VxNetSimState {
    $ctx = $global:VxCtx
    if (-not ($ctx.Sim.net -is [hashtable])) { $ctx.Sim.net = @{} }
    $n = $ctx.Sim.net
    foreach ($k in @('dns', 'mtu', 'qos')) { if (-not ($n[$k] -is [hashtable])) { $n[$k] = @{} } }
    return $n
}

function Test-VxNetSim { return [bool]$global:VxCtx.Simulate }

function Format-VxNetText([string]$Template, $Values) {
    $s = $Template
    foreach ($k in @($Values.Keys)) { $s = $s.Replace('{' + $k + '}', [string]$Values[$k]) }
    return $s
}

# ================================================================== adapters (read-only)

function Get-VxNetVirtualRx { return '(?i)virtual|vmware|hyper-v|vethernet|tap-|wireguard|loopback|virtualbox|npcap|bluetooth|zerotier|tailscale|docker|wan miniport|isatap|teredo' }

function Get-VxNetDriverInfo([string]$Guid) {
    $out = [ordered]@{ provider = ''; version = ''; date = ''; powerSaving = 'unknown' }
    try {
        $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
        foreach ($k in @(Get-ChildItem -LiteralPath $cls -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^[0-9]{4}$' })) {
            $p = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
            if ($null -eq $p -or [string]$p.NetCfgInstanceId -ne $Guid) { continue }
            $out.provider = [string]$p.ProviderName
            $out.version = [string]$p.DriverVersion
            $out.date = [string]$p.DriverDate
            $pc = $p.PnPCapabilities
            if ($null -ne $pc -and (([int]$pc -band 24) -eq 24)) { $out.powerSaving = 'off' } else { $out.powerSaving = 'on' }
            break
        }
    } catch { $null = $_ }
    return $out
}

function Get-VxNetAdaptersReal {
    $list = New-Object System.Collections.ArrayList
    foreach ($ni in @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces())) {
        try {
            $t = $ni.NetworkInterfaceType
            $kind = ''
            if ($t -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Wireless80211) { $kind = 'wifi' }
            elseif (@('Ethernet', 'GigabitEthernet', 'FastEthernetT', 'FastEthernetFx', 'Ethernet3Megabit') -contains [string]$t) { $kind = 'ethernet' }
            else { continue }
            $ip = $ni.GetIPProperties()
            $v4 = $null
            try { $v4 = $ip.GetIPv4Properties() } catch { $v4 = $null }
            $addr = ''
            foreach ($u in @($ip.UnicastAddresses)) { if ($u.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { $addr = $u.Address.ToString(); break } }
            $gw = ''
            foreach ($g in @($ip.GatewayAddresses)) { if ($g.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { $gw = $g.Address.ToString(); break } }
            $dns = New-Object System.Collections.Generic.List[string]
            foreach ($d in @($ip.DnsAddresses)) { if ($d.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) { $dns.Add($d.ToString()) } }
            $guid = [string]$ni.Id
            $static = @()
            try {
                $reg = Get-ItemProperty -LiteralPath ('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid) -ErrorAction SilentlyContinue
                if ($null -ne $reg -and -not [string]::IsNullOrWhiteSpace([string]$reg.NameServer)) { $static = @(([string]$reg.NameServer) -split '[,\s]+' | Where-Object { $_ }) }
            } catch { $null = $_ }
            $mtu = 0
            if ($null -ne $v4) { try { $mtu = [int]$v4.Mtu } catch { $mtu = 0 } }
            $speed = 0
            try { if ($ni.Speed -gt 0) { $speed = [int][math]::Round($ni.Speed / 1000000.0) } } catch { $speed = 0 }
            $drv = Get-VxNetDriverInfo $guid
            [void]$list.Add([ordered]@{
                    guid = $guid; name = [string]$ni.Name; description = [string]$ni.Description; kind = $kind
                    status = $(if ($ni.OperationalStatus -eq [System.Net.NetworkInformation.OperationalStatus]::Up) { 'up' } else { 'down' })
                    virtual = ([string]$ni.Description -match (Get-VxNetVirtualRx) -or [string]$ni.Name -match (Get-VxNetVirtualRx))
                    ipv4 = $addr; gateway = $gw; dns = $dns.ToArray(); dnsStatic = @($static); mtu = $mtu; linkMbit = $speed
                    mac = ((@($ni.GetPhysicalAddress().GetAddressBytes() | ForEach-Object { $_.ToString('X2') })) -join '-')
                    driver = [ordered]@{ provider = $drv.provider; version = $drv.version; date = $drv.date }; powerSaving = $drv.powerSaving
                })
        } catch { $null = $_ }
    }
    return $list.ToArray()
}

function Get-VxNetAdaptersSim {
    $sim = Get-VxNetSimData
    $st = Get-VxNetSimState
    $list = New-Object System.Collections.ArrayList
    foreach ($a in @($sim.adapters)) {
        $g = [string]$a.guid
        $dnsStatic = @(@(Get-VxProp $a 'dnsStatic' @()) | ForEach-Object { [string]$_ })
        $dns = @(@(Get-VxProp $a 'dns' @()) | ForEach-Object { [string]$_ })
        if ($st.dns.ContainsKey($g)) {
            $dnsStatic = @(@($st.dns[$g]) | ForEach-Object { [string]$_ })
            if ($dnsStatic.Count -gt 0) { $dns = $dnsStatic } else { $dns = @(@(Get-VxProp $a 'dns' @()) | ForEach-Object { [string]$_ }) }
        }
        $mtu = [int]$a.mtu
        if ($st.mtu.ContainsKey($g)) { $mtu = [int]$st.mtu[$g] }
        [void]$list.Add([ordered]@{
                guid = $g; name = [string]$a.name; description = [string]$a.description; kind = [string]$a.kind; status = [string]$a.status; virtual = [bool]$a.virtual
                ipv4 = [string]$a.ipv4; gateway = [string]$a.gateway; dns = $dns; dnsStatic = $dnsStatic; mtu = $mtu; linkMbit = [int]$a.linkMbit; mac = [string]$a.mac
                driver = [ordered]@{ provider = [string]$a.driver.provider; version = [string]$a.driver.version; date = [string]$a.driver.date }; powerSaving = [string]$a.powerSaving
            })
    }
    return $list.ToArray()
}

function Get-VxNetAdapters {
    if (Test-VxNetSim) { return @(Get-VxNetAdaptersSim) }
    return @(Get-VxNetAdaptersReal)
}

function Find-VxNetAdapter([string]$Guid) {
    foreach ($a in @(Get-VxNetAdapters)) { if ([string]::Equals([string]$a.guid, $Guid, [StringComparison]::OrdinalIgnoreCase)) { return $a } }
    return $null
}

# The adapter the PC reaches the internet through (up, has a gateway, not virtual).
function Get-VxNetMainAdapter($Adapters) {
    foreach ($a in @($Adapters)) { if ($a.status -eq 'up' -and -not $a.virtual -and $a.gateway) { return $a } }
    return $null
}

function Get-VxNetAutoTuning {
    if (Test-VxNetSim) {
        $st = Get-VxNetSimState
        if ($st.ContainsKey('autotuning')) { return [string]$st.autotuning }
        return [string](Get-VxNetSimData).tcp.autoTuning
    }
    try { return ([string](Get-NetTCPSetting -SettingName Internet -ErrorAction Stop).AutoTuningLevelLocal).ToLowerInvariant() } catch { return 'unknown' }
}

function Get-VxHostsPath { return [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$env:SystemRoot, 'System32'), 'drivers'), 'etc\hosts') }

function Get-VxNetHostsText {
    if (Test-VxNetSim) {
        $st = Get-VxNetSimState
        if ($st.ContainsKey('hosts')) { return [string]$st.hosts }
        return [string](Get-VxNetSimData).hosts
    }
    $p = Get-VxHostsPath
    if (-not [IO.File]::Exists($p)) { return '' }
    if (([IO.FileInfo]$p).Length -gt 262144) { throw 'Die hosts-Datei ist größer als 256 KB – VELOX fasst sie nicht an.' }
    return (Read-VxHostsFile $p)
}

# The hosts file as text. Notepad saves umlauts in comments as ANSI (Windows-1252) unless told otherwise: read as UTF-8 only when the
# bytes ARE valid UTF-8, else as Windows-1252 - never turn an "ä" into the replacement character and write that back (VELOX saves UTF-8).
function Read-VxHostsFile([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    try { return (New-Object System.Text.UTF8Encoding($false, $true)).GetString($bytes).TrimStart([char]0xFEFF) }
    catch { return [Text.Encoding]::GetEncoding(1252).GetString($bytes) }
}

function Get-VxHostsCustomLines([string]$Text) {
    $n = 0
    foreach ($l in ($Text -split "\r?\n")) {
        $t = $l.Trim()
        if (-not $t -or $t.StartsWith('#')) { continue }
        if ($t -match '^(127\.0\.0\.1|::1)\s+localhost$') { continue }
        $n++
    }
    return $n
}

function Get-VxNetQosPolicies {
    $prefix = [string](Get-VxNetData).qos.prefix
    if (Test-VxNetSim) {
        $st = Get-VxNetSimState
        $o = New-Object System.Collections.ArrayList
        foreach ($k in @($st.qos.Keys | Sort-Object)) { [void]$o.Add([ordered]@{ name = [string]$k; exe = [string]$st.qos[$k].exe; dscp = [int]$st.qos[$k].dscp }) }
        return $o.ToArray()
    }
    $o2 = New-Object System.Collections.ArrayList
    try {
        foreach ($p in @(Get-NetQosPolicy -PolicyStore localhost -ErrorAction Stop)) {
            if ([string]$p.Name -like ($prefix + '*')) { [void]$o2.Add([ordered]@{ name = [string]$p.Name; exe = [string]$p.AppPathNameMatchCondition; dscp = [int]$p.DSCPAction }) }
        }
    } catch { $null = $_ }
    return $o2.ToArray()
}

function Get-VxNetStateDto {
    $ctx = $global:VxCtx
    $d = Get-VxNetData
    $ad = @(Get-VxNetAdapters)
    $hosts = ''
    $hostsErr = $null
    try { $hosts = Get-VxNetHostsText } catch { $hostsErr = $_.Exception.Message }
    $dns = @()
    foreach ($a in $ad) { if ($a.status -eq 'up' -and -not $a.virtual) { foreach ($x in @($a.dns)) { if ($dns -notcontains $x) { $dns += $x } } } }
    return [ordered]@{
        simulate = [bool]$ctx.Simulate; windows = [bool]$ctx.Windows; admin = [bool]$ctx.Admin
        adapters = $ad
        tcp = [ordered]@{ autoTuning = (Get-VxNetAutoTuning) }
        dns = [ordered]@{ current = $dns }
        qos = [ordered]@{ policies = @(Get-VxNetQosPolicies); prefix = [string]$d.qos.prefix; values = @($d.qos.values); caveat = [string]$d.qos.caveat }
        hosts = [ordered]@{ customLines = $(if ($hostsErr) { $null } else { Get-VxHostsCustomLines $hosts }); error = $hostsErr }
        mtu = [ordered]@{ note = [string]$d.mtu.note; min = [int]$d.mtu.min; max = [int]$d.mtu.max }
        cannot = @($d.cannot)
        resetItems = @($d.resetItems)
        tcpTweaks = @($d.tcpTweaks)
        history = @(Get-VxNetHistory).Count
    }
}

# ================================================================== history

function Get-VxNetHistoryFile { return (Get-VxDataPath 'net-history.json') }

function Get-VxNetHistory {
    $f = Get-VxNetHistoryFile
    if (-not [IO.File]::Exists($f)) { return @() }
    try {
        $j = Read-VxJsonFile $f
        return @(@(Get-VxProp $j 'items' @()))
    } catch { return @() }
}

function Add-VxNetHistory($Entry) {
    $items = New-Object System.Collections.ArrayList
    [void]$items.Add($Entry)
    foreach ($x in @(Get-VxNetHistory)) { if ($items.Count -lt 20) { [void]$items.Add($x) } }
    Write-VxJsonFile -Path (Get-VxNetHistoryFile) -InputObject ([ordered]@{ version = 1; items = $items.ToArray() })
}

function Clear-VxNetHistory {
    $f = Get-VxNetHistoryFile
    if ([IO.File]::Exists($f)) { [IO.File]::Delete($f) }
}

# ================================================================== probes

# One live probe (graph): ICMP, or a TCP handshake when a port is given. { ok; ms; method; host; port }
function Invoke-VxNetProbe([string]$Target, [string]$Mode = '') {
    $tg = Resolve-VxLabTarget $Target 30120
    $explicit = ([string]$Target -match '(\]|[A-Za-z0-9]):\d{1,5}/?$')
    $port = 0
    $method = 'icmp'
    if ($Mode -eq 'tcp' -or ($explicit -and $Mode -ne 'icmp')) { $method = 'tcp'; $port = [int]$tg.port }
    if ($method -eq 'tcp' -and $port -le 0) { $port = 443 }
    if (-not (Test-VxLabNetReal)) {
        $t = [double]([DateTime]::UtcNow.Ticks / 10000000.0)
        $ms = [math]::Round(14.0 + 3.0 * [math]::Sin($t / 3.0) + (Get-Random -Minimum 0 -Maximum 20) / 10.0, 1)
        if ((Get-Random -Minimum 0 -Maximum 40) -eq 0) { return [ordered]@{ ok = $false; ms = $null; method = $method; host = $tg.host; port = $port; simulated = $true } }
        return [ordered]@{ ok = $true; ms = $ms; method = $method; host = $tg.host; port = $port; simulated = $true }
    }
    $r = $null
    if ($method -eq 'tcp') { $r = Invoke-VxTcpPing $tg.host $port 800 } else { $r = Invoke-VxIcmpPing $tg.host 800 }
    return [ordered]@{ ok = ($null -ne $r); ms = $r; method = $method; host = $tg.host; port = $port; simulated = $false }
}

function Test-VxNetDfPing([string]$Target, [int]$Payload, [int]$TimeoutMs = 1200) {
    $p = New-Object System.Net.NetworkInformation.Ping
    try {
        $opt = New-Object System.Net.NetworkInformation.PingOptions(64, $true)
        $buf = New-Object byte[] $Payload
        $r = $p.Send($Target, $TimeoutMs, $buf, $opt)
        return ($r.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
    } catch { return $false } finally { $p.Dispose() }
}

# ================================================================== verdict, findings, plan (pure)

function Get-VxNetSummary($Res) {
    $targets = @($Res.ping.targets | Where-Object { $_.id -ne 'custom' -and [int]$_.stats.received -gt 0 })
    $pingMs = $null; $jit = $null; $loss = $null
    if ($targets.Count -gt 0) {
        $sum = 0.0; $jm = 0.0; $lm = 0.0
        foreach ($t in $targets) {
            $sum += [double]$t.stats.avgMs
            if ($null -ne $t.stats.jitterMs -and [double]$t.stats.jitterMs -gt $jm) { $jm = [double]$t.stats.jitterMs }
            if ([double]$t.stats.lossPct -gt $lm) { $lm = [double]$t.stats.lossPct }
        }
        $pingMs = [math]::Round($sum / $targets.Count, 1); $jit = [math]::Round($jm, 1); $loss = [math]::Round($lm, 1)
    }
    $cur = @($Res.dns.resolvers | Where-Object { $_.current })
    $dnsMs = $null; $dnsLabel = ''
    if ($cur.Count -gt 0 -and $null -ne $cur[0].medianMs) { $dnsMs = [double]$cur[0].medianMs; $dnsLabel = [string]$cur[0].label }
    return [ordered]@{ pingMs = $pingMs; jitterMs = $jit; lossPct = $loss; grade = [string]$Res.bloat.grade; addedMs = [double]$Res.bloat.addedMs; dnsMs = $dnsMs; dnsLabel = $dnsLabel; servers = $targets.Count }
}

function Get-VxNetFindings($Res) {
    $d = Get-VxNetData
    $th = $d.thresholds
    $tx = $d.findings
    $s = $Res.summary
    $out = New-Object System.Collections.ArrayList
    if ($s.servers -eq 0) { return @() }
    if ($null -ne $s.lossPct -and [double]$s.lossPct -ge [double]$th.lossBadPct) { [void]$out.Add([ordered]@{ id = 'loss'; tone = 'bad'; text = (Format-VxNetText $tx.loss @{ n = (Format-VxNumber ([double]$s.lossPct) 1) }) }) }
    if ($null -ne $s.jitterMs -and [double]$s.jitterMs -ge [double]$th.jitterWarnMs) { [void]$out.Add([ordered]@{ id = 'jitter'; tone = 'warn'; text = (Format-VxNetText $tx.jitter @{ n = (Format-VxNumber ([double]$s.jitterMs) 1) }) }) }
    if ($null -ne $s.pingMs -and [double]$s.pingMs -ge [double]$th.pingHighMs) { [void]$out.Add([ordered]@{ id = 'far'; tone = 'warn'; text = (Format-VxNetText $tx.far @{ n = (Format-VxNumber ([double]$s.pingMs) 0) }) }) }
    if ([double]$s.addedMs -ge [double]$th.bloatWarnMs) { [void]$out.Add([ordered]@{ id = 'bloat'; tone = 'warn'; text = (Format-VxNetText $tx.bloat @{ n = (Format-VxNumber ([double]$s.addedMs) 0); g = $s.grade }) }) }
    elseif ([double]$s.addedMs -ge [double]$th.bloatMinorMs) { [void]$out.Add([ordered]@{ id = 'bloat-minor'; tone = 'info'; text = (Format-VxNetText $tx.bloatMinor @{ n = (Format-VxNumber ([double]$s.addedMs) 0); g = $s.grade }) }) }
    $dnsGain = Get-VxNetDnsGain $Res
    if ($null -ne $dnsGain) { [void]$out.Add([ordered]@{ id = 'dns'; tone = 'info'; text = (Format-VxNetText $tx.dns @{ cur = (Format-VxNumber ([double]$dnsGain.curMs) 0); best = $dnsGain.label; fast = (Format-VxNumber ([double]$dnsGain.fastMs) 0) }) }) }
    elseif ($null -ne $s.dnsMs) { [void]$out.Add([ordered]@{ id = 'dns-ok'; tone = 'good'; text = (Format-VxNetText $tx.dnsOk @{ cur = (Format-VxNumber ([double]$s.dnsMs) 0) }) }) }
    $v6 = $Res.ipv6
    if ($null -ne $v6 -and [bool]$v6.available -and $null -ne $v6.v4Ms -and $null -ne $v6.v6Ms -and ([double]$v6.v6Ms - [double]$v6.v4Ms) -ge [double]$th.ipv6SlowerMs) {
        [void]$out.Add([ordered]@{ id = 'ipv6'; tone = 'info'; text = (Format-VxNetText $tx.ipv6 @{ n = (Format-VxNumber ([double]$v6.v6Ms - [double]$v6.v4Ms) 0) }) })
    }
    $at = [string]$Res.system.autoTuning
    if ($at -and $at -ne 'normal' -and $at -ne 'unknown') { [void]$out.Add([ordered]@{ id = 'autotuning'; tone = 'info'; text = (Format-VxNetText $tx.autotuning @{ level = $at }) }) }
    return $out.ToArray()
}

# The resolver worth switching to: it must be clearly faster (ms AND share), else $null.
function Get-VxNetDnsGain($Res) {
    $th = (Get-VxNetData).thresholds
    $cur = @($Res.dns.resolvers | Where-Object { $_.current -and $null -ne $_.medianMs })
    $fast = @($Res.dns.resolvers | Where-Object { $_.fastest -and -not $_.current })
    if ($cur.Count -eq 0 -or $fast.Count -eq 0) { return $null }
    $c = [double]$cur[0].medianMs; $f = [double]$fast[0].medianMs
    if (($c - $f) -ge [double]$th.dnsMinGainMs -and $c -gt 0 -and (($c - $f) / $c) -ge [double]$th.dnsMinGainFactor) {
        return [ordered]@{ curMs = $c; fastMs = $f; id = [string]$fast[0].id; label = [string]$fast[0].label; tweak = [string]$fast[0].tweak }
    }
    return $null
}

function Get-VxNetVerdict($Res) {
    $d = (Get-VxNetData).verdicts
    $th = (Get-VxNetData).thresholds
    $s = $Res.summary
    $key = 'good'
    if ($s.servers -eq 0) { $key = 'offline' }
    elseif ($null -ne $s.lossPct -and [double]$s.lossPct -ge [double]$th.lossBadPct) { $key = 'loss' }
    elseif ($null -ne $s.jitterMs -and [double]$s.jitterMs -ge [double]$th.jitterWarnMs) { $key = 'jitter' }
    elseif ([double]$s.addedMs -ge [double]$th.bloatWarnMs) { $key = 'bloat' }
    elseif ($null -ne $s.pingMs -and [double]$s.pingMs -ge [double]$th.pingHighMs) { $key = 'far' }
    $v = $d.$key
    return [ordered]@{ key = $key; tone = [string]$v.tone; title = [string]$v.title; text = [string]$v.text }
}

function Get-VxNetTweakStatus([string]$Id) {
    $st = $global:VxCtx.State.statuses
    if ($null -ne $st -and $st.ContainsKey($Id)) { return [string]$st[$Id] }
    return 'unknown'
}

# Safe changes chosen from the findings. Items already in place or not for this PC are left out (and said so).
function Get-VxNetPlan($Res) {
    $d = Get-VxNetData
    $pl = $d.plan
    $items = New-Object System.Collections.ArrayList
    $skipped = New-Object System.Collections.ArrayList
    $seen = @{}
    $add = {
        param($tweakId, $reason, $optional, $extra)
        if ($seen.ContainsKey($tweakId)) { return }
        $seen[$tweakId] = $true
        $t = Get-VxTweak $tweakId
        if ($null -eq $t) { return }
        $stt = Get-VxNetTweakStatus $tweakId
        if ($stt -eq 'na') { [void]$skipped.Add([ordered]@{ id = $tweakId; name = [string]$t.name; why = 'Passt nicht zu diesem PC.' }); return }
        if ($stt -eq 'applied') { [void]$skipped.Add([ordered]@{ id = $tweakId; name = [string]$t.name; why = 'Ist schon eingestellt.' }); return }
        $revert = @()
        if ($null -ne $extra -and $extra.ContainsKey('revert')) { $revert = @($extra.revert) }
        [void]$items.Add([ordered]@{
                id = $tweakId; kind = 'tweak'; tweak = $tweakId; label = [string]$t.name; reason = [string]$reason; optional = [bool]$optional
                risk = [string]$t.risk; warning = [string](Get-VxProp $t 'warning' ''); needs = [string]$t.needs; revert = $revert
            })
    }
    $adapters = @($Res.system.adapters)
    $hasWifi = (@($adapters | Where-Object { $_.kind -eq 'wifi' -and -not $_.virtual }).Count -gt 0)
    $hasEth = (@($adapters | Where-Object { $_.kind -eq 'ethernet' -and -not $_.virtual }).Count -gt 0)
    $ids = @($Res.findings | ForEach-Object { [string]$_.id })
    # DNS first: the one change with a measurable effect
    $gain = Get-VxNetDnsGain $Res
    if ($null -ne $gain -and $gain.tweak) {
        $rev = @()
        foreach ($r in @($Res.dns.resolvers)) { if ($r.tweak -and $r.tweak -ne $gain.tweak -and (Get-VxNetTweakStatus ([string]$r.tweak)) -eq 'applied') { $rev += [string]$r.tweak } }
        & $add $gain.tweak ('Der Test zeigt {0} ms statt {1} ms beim Nachschlagen von Adressen. Das macht Seiten und Server-Listen schneller, nicht den Ping im Spiel.' -f (Format-VxNumber ([double]$gain.fastMs) 0), (Format-VxNumber ([double]$gain.curMs) 0)) $false @{ revert = $rev }
    }
    foreach ($x in @($pl.always)) { & $add ([string]$x.tweak) ([string]$x.reason) $false $null }
    if ($hasWifi) { foreach ($x in @($pl.wifi)) { & $add ([string]$x.tweak) ([string]$x.reason) $false $null } }
    if ($hasEth) { foreach ($x in @($pl.ethernet)) { & $add ([string]$x.tweak) ([string]$x.reason) $false $null } }
    if ($ids -contains 'jitter' -or $ids -contains 'loss') { foreach ($x in @($pl.onJitterOrLoss)) { & $add ([string]$x.tweak) ([string]$x.reason) ([bool](Get-VxProp $x 'optional' $false)) $null } }
    if ($Res.ping.targets | Where-Object { $_.id -eq 'custom' -and $_.method -eq 'tcp' }) { foreach ($x in @($pl.onTcpServer)) { & $add ([string]$x.tweak) ([string]$x.reason) $false $null } }
    if ($ids -contains 'ipv6') { foreach ($x in @($pl.onIpv6Slow)) { & $add ([string]$x.tweak) ([string]$x.reason) ([bool](Get-VxProp $x 'optional' $false)) $null } }
    $at = [string]$Res.system.autoTuning
    if ($at -and $at -ne 'normal' -and $at -ne 'unknown') {
        [void]$items.Add([ordered]@{ id = 'autotuning'; kind = 'autotuning'; tweak = $null; label = 'TCP-Empfangspuffer auf „normal“'; reason = ('Windows begrenzt den Empfangspuffer (steht auf „{0}“). „Normal“ ist der Windows-Standard und lässt Downloads wieder voll laufen.' -f $at); optional = $false; risk = 'safe'; warning = ''; needs = 'none'; revert = @() })
    }
    [void]$items.Add([ordered]@{ id = 'flushdns'; kind = 'flushdns'; tweak = $null; label = 'DNS-Zwischenspeicher leeren'; reason = 'Windows vergisst gemerkte Adressen und fragt frisch nach. Einmalig, nichts bleibt zurück.'; optional = $false; risk = 'safe'; warning = ''; needs = 'none'; revert = @() })
    return [ordered]@{ items = $items.ToArray(); skipped = $skipped.ToArray() }
}

# Before/after with honest wording: a difference inside the measurement noise is said to be noise.
function Compare-VxNetResults($Before, $After) {
    $nz = (Get-VxNetData).thresholds.noise
    $rows = New-Object System.Collections.ArrayList
    $cmp = {
        param($key, $label, $unit, $b, $a, $noiseMs, $factor)
        if ($null -eq $b -or $null -eq $a) { return }
        $delta = [double]$a - [double]$b
        $tol = [double]$noiseMs
        if ($null -ne $factor) { $tol = [math]::Max($tol, [double]$factor * [math]::Abs([double]$b)) }
        $v = 'same'
        if ($delta -le -$tol) { $v = 'better' } elseif ($delta -ge $tol) { $v = 'worse' }
        [void]$rows.Add([ordered]@{ key = $key; label = $label; unit = $unit; before = [double]$b; after = [double]$a; delta = [math]::Round($delta, 1); verdict = $v })
    }
    & $cmp 'ping' 'Ping' 'ms' $Before.pingMs $After.pingMs ([double]$nz.pingMs) ([double]$nz.pingFactor)
    & $cmp 'jitter' 'Schwankung' 'ms' $Before.jitterMs $After.jitterMs ([double]$nz.jitterMs) $null
    & $cmp 'loss' 'Paketverlust' '%' $Before.lossPct $After.lossPct ([double]$nz.lossPct) $null
    & $cmp 'bloat' 'Verzögerung unter Last' 'ms' $Before.addedMs $After.addedMs ([double]$nz.bloatMs) $null
    & $cmp 'dns' 'DNS-Abfrage' 'ms' $Before.dnsMs $After.dnsMs ([double]$nz.dnsMs) ([double]$nz.pingFactor)
    $better = @($rows | Where-Object { $_.verdict -eq 'better' })
    $worse = @($rows | Where-Object { $_.verdict -eq 'worse' })
    $same = @($rows | Where-Object { $_.verdict -eq 'same' })
    $headline = ''
    if ($better.Count -eq 0 -and $worse.Count -eq 0) { $headline = 'Unterschied innerhalb der Messschwankung – gemessen hat sich nichts spürbar verändert.' }
    elseif ($worse.Count -gt 0 -and $better.Count -eq 0) { $headline = 'Etwas schlechter gemessen. Das kann auch Schwankung sein – miss in ein paar Minuten noch einmal.' }
    else {
        $headline = 'Messbar besser: ' + ((@($better | ForEach-Object { $_.label })) -join ', ') + '.'
        if ($worse.Count -gt 0) { $headline += ' Etwas schlechter: ' + ((@($worse | ForEach-Object { $_.label })) -join ', ') + ' – das kann Schwankung sein.' }
    }
    $note = ''
    if ($same.Count -gt 0 -and ($better.Count -gt 0 -or $worse.Count -gt 0)) { $note = ((@($same | ForEach-Object { $_.label })) -join ', ') + ': Unterschied innerhalb der Messschwankung.' }
    return [ordered]@{ rows = $rows.ToArray(); headline = $headline; note = $note; better = $better.Count; worse = $worse.Count; same = $same.Count }
}

# ================================================================== the guided test (job net-test)

function Set-VxProgressRange([double]$From, [double]$To) { $global:VxProgressMap = @($From, $To) }
function Clear-VxProgressRange { $global:VxProgressMap = $null }

function Invoke-VxNetIpv6Probe {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('TestNetIpv6') -and $null -ne $ctx.TestNetIpv6) { return [ordered]@{ available = $true; v4Ms = [double]$ctx.TestNetIpv6.v4; v6Ms = [double]$ctx.TestNetIpv6.v6 } }
    if (-not (Test-VxLabNetReal)) {
        if ([bool](Get-VxNetSimData).ipv6.available) { return [ordered]@{ available = $true; v4Ms = 12.0; v6Ms = 14.0 } }
        return [ordered]@{ available = $false; v4Ms = $null; v6Ms = $null }
    }
    $v4 = New-Object System.Collections.ArrayList; $v6 = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt 5; $i++) {
        Test-VxCancel
        $a = Invoke-VxTcpPing '1.1.1.1' 443 1200; if ($null -ne $a) { [void]$v4.Add([double]$a) }
        $b = Invoke-VxTcpPing '2606:4700:4700::1111' 443 1200; if ($null -ne $b) { [void]$v6.Add([double]$b) }
    }
    if ($v6.Count -eq 0 -or $v4.Count -eq 0) { return [ordered]@{ available = $false; v4Ms = $null; v6Ms = $null } }
    return [ordered]@{ available = $true; v4Ms = [math]::Round((Get-VxMedian ([double[]]$v4.ToArray())), 1); v6Ms = [math]::Round((Get-VxMedian ([double[]]$v6.ToArray())), 1) }
}

# In Testmodus the DNS bench always starts from "your router"; after VELOX set a provider the picture changes.
function Update-VxNetSimDnsCurrent($Dns) {
    if (-not (Test-VxNetSim)) { return }
    $applied = $null
    foreach ($r in @($Dns.resolvers)) { if ($r.tweak -and (Get-VxNetTweakStatus ([string]$r.tweak)) -eq 'applied') { $applied = [string]$r.id } }
    if ($null -eq $applied) { return }
    $rows = New-Object System.Collections.ArrayList
    foreach ($r in @($Dns.resolvers)) {
        if ($r.id -eq 'current') { continue }
        $r['current'] = ($r.id -eq $applied)
        $r['fastest'] = $false
        [void]$rows.Add($r)
    }
    $ok = @($rows | Where-Object { $null -ne $_.medianMs } | Sort-Object { [double]$_.medianMs })
    if ($ok.Count -gt 0) { $ok[0]['fastest'] = $true }
    $Dns['resolvers'] = @($rows.ToArray() | Sort-Object { if ($null -eq $_.medianMs) { 99999 } else { [double]$_.medianMs } })
    $Dns['fastest'] = $(if ($ok.Count -gt 0) { [string]$ok[0].id } else { $null })
    $Dns['gainMs'] = $null
    $Dns['current'] = @([string]($rows | Where-Object { $_.current } | Select-Object -First 1).ip)
}

# Job net-test { server?, label?, beforeId? }
function Invoke-VxNetTestJob($Params) {
    $ctx = $global:VxCtx
    $server = ([string](Get-VxProp $Params 'server' '')).Trim()
    $label = [string](Get-VxProp $Params 'label' 'Netzwerk-Test')
    $beforeId = [string](Get-VxProp $Params 'beforeId' '')
    $adapters = @(Get-VxNetAdapters)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        Set-VxProgressRange 0.0 0.34
        $ping = Invoke-VxLabNetJob @{ targets = @('cloudflare', 'google', 'quad9'); custom = $server; count = 10 }
        Set-VxProgressRange 0.34 0.8
        $bloat = Invoke-VxLabBufferbloatJob @{}
        Set-VxProgressRange 0.8 0.95
        $dns = Invoke-VxLabDnsBenchJob @{}
        Update-VxNetSimDnsCurrent $dns
    } finally { Clear-VxProgressRange }
    Set-VxProgress 0.96 'IPv6 wird geprüft …'
    $v6 = Invoke-VxNetIpv6Probe
    Set-VxProgress 0.99 'Auswertung …'
    $res = [ordered]@{
        id = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (Get-Random -Minimum 100 -Maximum 999)
        at = (Get-VxNowIso); label = $label; simulated = (Test-VxNetSim)
        ping = [ordered]@{ targets = @($ping.targets); count = $ping.count }
        bloat = $bloat
        dns = $dns
        ipv6 = $v6
        system = [ordered]@{ autoTuning = (Get-VxNetAutoTuning); adapters = @($adapters | ForEach-Object { [ordered]@{ guid = $_.guid; name = $_.name; kind = $_.kind; status = $_.status; virtual = $_.virtual } }) }
    }
    $res['summary'] = Get-VxNetSummary $res
    $res['verdict'] = Get-VxNetVerdict $res
    $res['findings'] = @(Get-VxNetFindings $res)
    $res['plan'] = Get-VxNetPlan $res
    if ($beforeId) {
        $b = @(Get-VxNetHistory | Where-Object { [string](Get-VxProp $_ 'id') -eq $beforeId } | Select-Object -First 1)
        if ($b.Count -gt 0) { $res['compare'] = Compare-VxNetResults (Get-VxProp $b[0] 'summary') $res.summary }
    }
    Add-VxNetHistory ([ordered]@{ id = $res.id; at = $res.at; label = $label; simulated = $res.simulated; verdict = [ordered]@{ key = $res.verdict.key; tone = $res.verdict.tone; title = $res.verdict.title }; summary = $res.summary; server = $server })
    $res['durationMs'] = [int]$sw.ElapsedMilliseconds
    Set-VxProgress 1 'Fertig'
    Write-VxLog 'ok' ('Netzwerk-Test: {0}' -f $res.verdict.title)
    return $res
}

# ================================================================== MTU path discovery (job net-mtu)

function Invoke-VxNetMtuJob($Params) {
    $d = Get-VxNetData
    $adapters = @(Get-VxNetAdapters)
    $main = Get-VxNetMainAdapter $adapters
    if ($null -eq $main) { throw 'Kein Netzwerkadapter mit Internetverbindung gefunden.' }
    $real = Test-VxLabNetReal
    $target = [string](Get-VxProp $Params 'target' '')
    if (-not $target) { $target = [string]@($d.mtu.targets)[0] }
    $payload = 0
    if ($real) {
        $hi = [math]::Min([math]::Max([int]$main.mtu, 1500) - 28, 8972)
        $lo = [int]$d.mtu.min - 28
        Set-VxProgress 0.05 ('Prüfe den Weg zu ' + $target + ' …')
        if (-not (Test-VxNetDfPing $target $lo)) {
            # the first target may block ping: try the second before giving up
            $target = [string]@($d.mtu.targets)[1]
            if (-not (Test-VxNetDfPing $target $lo)) { throw 'Das Ziel antwortet nicht auf Ping – die MTU lässt sich so nicht messen. Prüfe deine Verbindung.' }
        }
        if (Test-VxNetDfPing $target $hi) { $payload = $hi }
        else {
            $good = $lo; $bad = $hi
            $steps = 0
            while (($bad - $good) -gt 1 -and $steps -lt 16) {
                Test-VxCancel
                $steps++
                $mid = [int][math]::Floor(($good + $bad) / 2)
                Set-VxProgress (0.1 + 0.85 * $steps / 12) ('Teste Paketgröße {0} …' -f ($mid + 28))
                if (Test-VxNetDfPing $target $mid) { $good = $mid } else { $bad = $mid }
            }
            $payload = $good
        }
    } else {
        foreach ($p in @(0.2, 0.5, 0.8)) { Test-VxCancel; Set-VxProgress $p 'MTU-Test (Testmodus) …'; Start-Sleep -Milliseconds 60 }
        $payload = [int](Get-VxNetSimData).mtu.payload
    }
    $mtu = $payload + 28
    $cur = [int]$main.mtu
    $rec = 'keep'
    $text = 'Dein Weg nimmt volle Pakete ({0} Byte). Hier gibt es nichts zu ändern.' -f $mtu
    if ($mtu -lt $cur) {
        $rec = 'lower'
        $text = 'Dein Weg nimmt nur Pakete bis {0} Byte, der Adapter steht auf {1}. Zu große Pakete werden zerstückelt oder gehen verloren – das kann Aussetzer verursachen. Du kannst die MTU auf {0} stellen.' -f $mtu, $cur
    }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ simulated = (-not $real); target = $target; payload = $payload; mtu = $mtu; adapterMtu = $cur; adapterGuid = [string]$main.guid; adapterName = [string]$main.name; recommendation = $rec; text = $text; at = (Get-VxNowIso) }
}

# ================================================================== journalled network changes (op "netcfg")

function Test-VxNetServerList($Servers) {
    $l = @($Servers)
    if ($l.Count -gt 4) { return $false }
    foreach ($s in $l) { $ip = $null; if (-not [System.Net.IPAddress]::TryParse([string]$s, [ref]$ip)) { return $false } }
    return $true
}

function Get-VxNetIfIndex([string]$Guid) {
    $a = Get-NetAdapter -ErrorAction Stop | Where-Object { [string]::Equals([string]$_.InterfaceGuid, $Guid, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
    if ($null -eq $a) { throw 'Der Netzwerkadapter wurde nicht gefunden.' }
    return [int]$a.ifIndex
}

# Static DNS servers of one adapter ($Servers empty = back to "automatic"). True when something changed.
function Set-VxNetDnsJ($J, [string]$Guid, [string[]]$Servers) {
    $a = Find-VxNetAdapter $Guid
    if ($null -eq $a) { throw 'Der Netzwerkadapter wurde nicht gefunden.' }
    $Servers = @(@($Servers) | Where-Object { $_ } | ForEach-Object { [string]$_ })
    if (-not (Test-VxNetServerList $Servers)) { throw 'Ungültige DNS-Adresse (höchstens vier IPv4- oder IPv6-Adressen).' }
    $before = @($a.dnsStatic)
    if (($before -join ',') -eq ($Servers -join ',')) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'dns'; adapter = [ordered]@{ guid = [string]$a.guid; name = [string]$a.name }; before = [ordered]@{ servers = $before }; after = [ordered]@{ servers = $Servers } })
    if (Test-VxNetSim) { (Get-VxNetSimState).dns[[string]$a.guid] = @($Servers); return $true }
    $idx = Get-VxNetIfIndex ([string]$a.guid)
    if ($Servers.Count -eq 0) { Set-DnsClientServerAddress -InterfaceIndex $idx -ResetServerAddresses -ErrorAction Stop }
    else { Set-DnsClientServerAddress -InterfaceIndex $idx -ServerAddresses $Servers -ErrorAction Stop }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    return $true
}

function Set-VxNetMtuJ($J, [string]$Guid, [int]$Mtu) {
    $d = Get-VxNetData
    if ($Mtu -lt [int]$d.mtu.min -or $Mtu -gt [int]$d.mtu.max) { throw ('Die MTU muss zwischen {0} und {1} liegen.' -f $d.mtu.min, $d.mtu.max) }
    $a = Find-VxNetAdapter $Guid
    if ($null -eq $a) { throw 'Der Netzwerkadapter wurde nicht gefunden.' }
    $before = [int]$a.mtu
    if ($before -eq $Mtu) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'mtu'; adapter = [ordered]@{ guid = [string]$a.guid; name = [string]$a.name }; before = $before; after = $Mtu })
    if (Test-VxNetSim) { (Get-VxNetSimState).mtu[[string]$a.guid] = $Mtu; return $true }
    $idx = Get-VxNetIfIndex ([string]$a.guid)
    Set-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4 -NlMtuBytes $Mtu -ErrorAction Stop
    return $true
}

function Set-VxNetAutoTuningJ($J, [string]$Level) {
    if (@('normal', 'disabled', 'highlyrestricted', 'restricted', 'experimental') -notcontains $Level) { throw 'Unbekannte Auto-Tuning-Stufe.' }
    $before = Get-VxNetAutoTuning
    if ($before -eq $Level -or $before -eq 'unknown') { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'autotuning'; before = $before; after = $Level })
    if (Test-VxNetSim) { (Get-VxNetSimState).autotuning = $Level; return $true }
    $r = Invoke-VxNative -FilePath (Get-VxSystemTool 'netsh.exe') -Arguments @('int', 'tcp', 'set', 'global', ('autotuninglevel=' + $Level)) -TimeoutSec 30
    if ($r.ExitCode -ne 0) { throw ('netsh fehlgeschlagen: ' + ($r.Output + $r.Error).Trim()) }
    return $true
}

function Test-VxNetQosName([string]$Name) { return ($Name -match '^VELOX-[A-Za-z0-9._-]{1,48}$') }
function Test-VxNetExeName([string]$Exe) { return ($Exe -match '^[A-Za-z0-9_. -]{1,64}\.exe$') }

# A DSCP policy for one game exe in the machine's local policy store (removable). Returns the policy name or $null.
function New-VxNetQosJ($J, [string]$Exe, [int]$Dscp) {
    if (-not (Test-VxNetExeName $Exe)) { throw 'Der Programmname muss auf .exe enden (z. B. GTA5.exe).' }
    if ($Dscp -lt 0 -or $Dscp -gt 63) { throw 'DSCP liegt zwischen 0 und 63.' }
    $name = 'VELOX-' + ($Exe -replace '(?i)\.exe$', '') -replace '[^A-Za-z0-9._-]', '-'
    if ($name.Length -gt 54) { $name = $name.Substring(0, 54) }
    $existing = @(Get-VxNetQosPolicies | Where-Object { $_.name -eq $name })
    if ($existing.Count -gt 0 -and [int]$existing[0].dscp -eq $Dscp) { return $null }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'qos'; name = $name; before = [ordered]@{ exists = ($existing.Count -gt 0); exe = $(if ($existing.Count -gt 0) { [string]$existing[0].exe } else { $null }); dscp = $(if ($existing.Count -gt 0) { [int]$existing[0].dscp } else { $null }) }; after = [ordered]@{ exists = $true; exe = $Exe; dscp = $Dscp } })
    if (Test-VxNetSim) { (Get-VxNetSimState).qos[$name] = @{ exe = $Exe; dscp = $Dscp }; return $name }
    if ($existing.Count -gt 0) { Remove-NetQosPolicy -Name $name -PolicyStore localhost -Confirm:$false -ErrorAction Stop }
    New-NetQosPolicy -Name $name -PolicyStore localhost -AppPathNameMatchCondition $Exe -DSCPAction $Dscp -NetworkProfile All -ErrorAction Stop | Out-Null
    return $name
}

function Remove-VxNetQosJ($J, [string]$Name) {
    if (-not (Test-VxNetQosName $Name)) { throw 'Das ist keine VELOX-Richtlinie.' }
    $existing = @(Get-VxNetQosPolicies | Where-Object { $_.name -eq $Name })
    if ($existing.Count -eq 0) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'qos'; name = $Name; before = [ordered]@{ exists = $true; exe = [string]$existing[0].exe; dscp = [int]$existing[0].dscp }; after = [ordered]@{ exists = $false; exe = $null; dscp = $null } })
    if (Test-VxNetSim) { (Get-VxNetSimState).qos.Remove($Name); return $true }
    Remove-NetQosPolicy -Name $Name -PolicyStore localhost -Confirm:$false -ErrorAction Stop
    return $true
}

function Set-VxNetHostsJ($J, [string]$Text) {
    if ($Text.Length -gt 262144 -or $Text.Contains([string][char]0)) { throw 'Die hosts-Datei ist ungültig oder zu groß.' }
    $before = Get-VxNetHostsText
    if ($before -eq $Text) { return $false }
    Add-VxJournalEntry $J ([ordered]@{ op = 'netcfg'; kind = 'hosts'; before = $before; after = $Text })
    if (Test-VxNetSim) { (Get-VxNetSimState).hosts = $Text; return $true }
    [IO.File]::WriteAllText((Get-VxHostsPath), $Text, (New-Object System.Text.UTF8Encoding($false)))
    return $true
}

function Restore-VxNetCfgEntry($J, $E) {
    $kind = [string](Get-VxProp $E 'kind')
    $before = Get-VxProp $E 'before'
    switch ($kind) {
        'dns' { $null = Set-VxNetDnsJ $J ([string](Get-VxProp (Get-VxProp $E 'adapter') 'guid')) @(@(Get-VxProp $before 'servers' @()) | ForEach-Object { [string]$_ }) }
        'mtu' { $null = Set-VxNetMtuJ $J ([string](Get-VxProp (Get-VxProp $E 'adapter') 'guid')) ([int]$before) }
        'autotuning' { $null = Set-VxNetAutoTuningJ $J ([string]$before) }
        'qos' {
            if ((Get-VxProp $before 'exists') -eq $true) { $null = New-VxNetQosJ $J ([string](Get-VxProp $before 'exe')) ([int](Get-VxProp $before 'dscp')) }
            else { $null = Remove-VxNetQosJ $J ([string](Get-VxProp $E 'name')) }
        }
        'hosts' { $null = Set-VxNetHostsJ $J ([string]$before) }
        default { throw "Netzwerk-Eintrag '$kind' kann nicht rückgängig gemacht werden." }
    }
}

# $null when the journal entry may be replayed, else a German reason (journals are untrusted input).
function Test-VxNetCfgEntryAllowed($E) {
    $no = 'passt zu keiner VELOX-Netzwerkeinstellung und wird aus Sicherheitsgründen nicht wiederhergestellt.'
    $kind = [string](Get-VxProp $E 'kind')
    $before = Get-VxProp $E 'before'
    $guidRx = '^\{?[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}?$'
    switch ($kind) {
        'dns' {
            if ([string](Get-VxProp (Get-VxProp $E 'adapter') 'guid') -notmatch $guidRx) { return $no }
            if (-not (Test-VxNetServerList @(Get-VxProp $before 'servers' @()))) { return $no }
            return $null
        }
        'mtu' {
            if ([string](Get-VxProp (Get-VxProp $E 'adapter') 'guid') -notmatch $guidRx) { return $no }
            $m = 0
            if (-not [int]::TryParse([string]$before, [ref]$m) -or $m -lt 576 -or $m -gt 9000) { return $no }
            return $null
        }
        'autotuning' { if (@('normal', 'disabled', 'highlyrestricted', 'restricted', 'experimental') -contains [string]$before) { return $null }; return $no }
        'qos' {
            if (-not (Test-VxNetQosName ([string](Get-VxProp $E 'name')))) { return $no }
            if ((Get-VxProp $before 'exists') -eq $true) {
                if (-not (Test-VxNetExeName ([string](Get-VxProp $before 'exe')))) { return $no }
                $dv = 0
                if (-not [int]::TryParse([string](Get-VxProp $before 'dscp'), [ref]$dv) -or $dv -lt 0 -or $dv -gt 63) { return $no }
            }
            return $null
        }
        'hosts' { if ($before -is [string] -and ([string]$before).Length -le 262144 -and -not ([string]$before).Contains([string][char]0)) { return $null }; return $no }
    }
    return $no
}

function Get-VxNetCfgLabel($E) {
    $kind = [string](Get-VxProp $E 'kind')
    switch ($kind) {
        'dns' { return ('DNS von ' + [string](Get-VxProp (Get-VxProp $E 'adapter') 'name')) }
        'mtu' { return ('MTU von ' + [string](Get-VxProp (Get-VxProp $E 'adapter') 'name')) }
        'autotuning' { return 'TCP-Auto-Tuning' }
        'qos' { return ('Prioritäts-Regel ' + [string](Get-VxProp $E 'name')) }
        'hosts' { return 'hosts-Datei' }
    }
    return 'Netzwerk'
}

# ================================================================== applying (job net-apply)

# Job net-apply { label?, tweaks[], revertTweaks[], autotuning?, flushDns?, dns?:{servers[], adapters[]|'all'|resetAdapters[]}, mtu?:{guid, mtu}, qos?:{exe, dscp}, qosRemove?:name }
function Invoke-VxNetApplyJob($Params) {
    $ctx = $global:VxCtx
    $label = [string](Get-VxProp $Params 'label' 'Netzwerk optimieren')
    $tweaks = @(@(Get-VxProp $Params 'tweaks' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    $revertIds = @(@(Get-VxProp $Params 'revertTweaks' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)
    $J = New-VxJournal 'apply' $label
    $results = New-Object System.Collections.ArrayList
    $changes = New-Object System.Collections.ArrayList
    $changedTweaks = New-Object System.Collections.ArrayList
    $backupId = $null
    Set-VxProgress 0.03 'Bereite Änderungen vor …'
    Invoke-VxAutoRestorePoint $label $J $false 'plan' ($tweaks.Count + 10)
    $n = 0
    $total = [math]::Max(1, $tweaks.Count + $revertIds.Count + 4)
    try {
        foreach ($pair in @(@($revertIds | ForEach-Object { , @('revert', $_) }) + @($tweaks | ForEach-Object { , @('apply', $_) }))) {
            if ($null -eq $pair) { continue }
            Test-VxCancel
            $n++
            $mode = [string]$pair[0]; $id = [string]$pair[1]
            $t = Get-VxTweak $id
            if ($null -eq $t -or [string](Get-VxProp $t 'id') -notlike 'network.*') {
                [void]$results.Add([ordered]@{ id = $id; ok = $false; status = $null; error = 'Das ist keine Netzwerk-Einstellung.' })
                continue
            }
            Set-VxProgress (0.05 + 0.8 * $n / $total) ('{0}: {1}' -f $(if ($mode -eq 'apply') { 'Wende an' } else { 'Setze zurück' }), $t.name)
            $r = Invoke-VxTweakChange $t $mode $J
            if ($r.ok) { if ($r.changed -gt 0) { [void]$changedTweaks.Add($t); [void]$changes.Add([string]$t.name) } }
            else { Write-VxLog 'error' ('{0}: {1}' -f $t.name, $r.error) }
            if ($null -ne $r.status) { $ctx.State.statuses[$id] = $r.status }
            [void]$results.Add([ordered]@{ id = $id; ok = [bool]$r.ok; status = $r.status; error = $r.error })
        }
        if ([bool](Get-VxProp $Params 'autotuning' $false)) {
            Set-VxProgress 0.86 'Empfangspuffer wird eingestellt …'
            try { if (Set-VxNetAutoTuningJ $J 'normal') { [void]$changes.Add('TCP-Empfangspuffer auf „normal“') } ; [void]$results.Add([ordered]@{ id = 'autotuning'; ok = $true; status = 'applied'; error = $null }) }
            catch { [void]$results.Add([ordered]@{ id = 'autotuning'; ok = $false; status = $null; error = $_.Exception.Message }); Write-VxLog 'error' $_.Exception.Message }
        }
        $dns = Get-VxProp $Params 'dns'
        if ($null -ne $dns) {
            Set-VxProgress 0.9 'DNS wird eingestellt …'
            $servers = @(@(Get-VxProp $dns 'servers' @()) | ForEach-Object { [string]$_ })
            $guids = @(@(Get-VxProp $dns 'adapters' @()) | ForEach-Object { [string]$_ })
            if ($guids.Count -eq 0 -or $guids -contains 'all') { $guids = @(Get-VxNetAdapters | Where-Object { -not $_.virtual -and $_.status -eq 'up' } | ForEach-Object { [string]$_.guid }) }
            foreach ($g in $guids) {
                try {
                    if (Set-VxNetDnsJ $J $g $servers) { $an = (Find-VxNetAdapter $g).name; [void]$changes.Add($(if ($servers.Count -gt 0) { 'DNS von ' + $an + ': ' + ($servers -join ', ') } else { 'DNS von ' + $an + ' wieder automatisch' })) }
                    [void]$results.Add([ordered]@{ id = 'dns:' + $g; ok = $true; status = 'applied'; error = $null })
                } catch { [void]$results.Add([ordered]@{ id = 'dns:' + $g; ok = $false; status = $null; error = $_.Exception.Message }); Write-VxLog 'error' $_.Exception.Message }
            }
        }
        $mtu = Get-VxProp $Params 'mtu'
        if ($null -ne $mtu) {
            Set-VxProgress 0.93 'MTU wird eingestellt …'
            try { if (Set-VxNetMtuJ $J ([string](Get-VxProp $mtu 'guid')) ([int](Get-VxProp $mtu 'mtu'))) { [void]$changes.Add('MTU auf ' + [int](Get-VxProp $mtu 'mtu')) }; [void]$results.Add([ordered]@{ id = 'mtu'; ok = $true; status = 'applied'; error = $null }) }
            catch { [void]$results.Add([ordered]@{ id = 'mtu'; ok = $false; status = $null; error = $_.Exception.Message }); Write-VxLog 'error' $_.Exception.Message }
        }
        $qos = Get-VxProp $Params 'qos'
        if ($null -ne $qos) {
            Set-VxProgress 0.95 'Prioritäts-Regel wird angelegt …'
            try { $nm = New-VxNetQosJ $J ([string](Get-VxProp $qos 'exe')) ([int](Get-VxProp $qos 'dscp')); if ($nm) { [void]$changes.Add('Prioritäts-Regel für ' + [string](Get-VxProp $qos 'exe')) }; [void]$results.Add([ordered]@{ id = 'qos'; ok = $true; status = 'applied'; error = $null }) }
            catch { [void]$results.Add([ordered]@{ id = 'qos'; ok = $false; status = $null; error = $_.Exception.Message }); Write-VxLog 'error' $_.Exception.Message }
        }
        $qr = [string](Get-VxProp $Params 'qosRemove' '')
        if ($qr) {
            try { if (Remove-VxNetQosJ $J $qr) { [void]$changes.Add('Prioritäts-Regel ' + $qr + ' entfernt') }; [void]$results.Add([ordered]@{ id = 'qos-remove'; ok = $true; status = 'default'; error = $null }) }
            catch { [void]$results.Add([ordered]@{ id = 'qos-remove'; ok = $false; status = $null; error = $_.Exception.Message }); Write-VxLog 'error' $_.Exception.Message }
        }
        if ([bool](Get-VxProp $Params 'flushDns' $false)) {
            Set-VxProgress 0.97 'DNS-Zwischenspeicher wird geleert …'
            if (Test-VxNetSim) { Write-VxLog 'info' '[Testmodus] DNS-Zwischenspeicher leeren nur vermerkt' }
            else { try { Clear-DnsClientCache -ErrorAction Stop } catch { $null = Invoke-VxNative -FilePath (Get-VxSystemTool 'ipconfig.exe') -Arguments @('/flushdns') -TimeoutSec 20 } }
            [void]$changes.Add('DNS-Zwischenspeicher geleert')
        }
    } finally {
        Set-VxProgress 0.98 'Speichere Sicherung …'
        $backupId = Complete-VxJournal $J
        $needs = Get-VxNeedsOf $changedTweaks.ToArray()
        foreach ($k in @('explorer', 'reboot', 'logoff')) { if ($needs[$k]) { Add-VxNeeds $k } }
        try {
            $okIds = @{}
            foreach ($x in $results) { if ($x.ok) { $okIds[[string]$x.id] = $true } }
            Update-VxForeignAfterTweaks @($changedTweaks | Where-Object { $okIds.ContainsKey([string]$_.id) })
        } catch { $null = $_ }
        Save-VxState
        Save-VxSim
    }
    Set-VxProgress 1 'Fertig'
    $failed = @($results | Where-Object { -not $_.ok }).Count
    Write-VxLog 'ok' ('Netzwerk: {0} Änderung(en), {1} Fehler.' -f $changes.Count, $failed)
    return [ordered]@{ results = $results.ToArray(); changes = $changes.ToArray(); backupId = $backupId; needs = $needs; failed = $failed }
}

# ================================================================== reset (job net-reset)

# Job net-reset { items:['dns','winsock','ip','hosts'], confirmed:true }
function Invoke-VxNetResetJob($Params) {
    if (-not [bool](Get-VxProp $Params 'confirmed' $false)) { throw 'Das Zurücksetzen muss ausdrücklich bestätigt werden.' }
    $d = Get-VxNetData
    $want = @(@(Get-VxProp $Params 'items' @()) | ForEach-Object { [string]$_ })
    $known = @($d.resetItems | ForEach-Object { [string]$_.id })
    foreach ($w in $want) { if ($known -notcontains $w) { throw ("Unbekannter Punkt '{0}'." -f $w) } }
    if ($want.Count -eq 0) { throw 'Bitte mindestens einen Punkt wählen.' }
    $J = New-VxJournal 'apply' 'Netzwerk zurücksetzen'
    $done = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    $needsReboot = $false
    $sim = Test-VxNetSim
    Set-VxProgress 0.05 'Sichere den Ausgangszustand …'
    Invoke-VxAutoRestorePoint 'Netzwerk zurücksetzen' $J $true 'plan' 99
    $backupId = $null
    try {
        $i = 0
        foreach ($w in $want) {
            Test-VxCancel
            $i++
            Set-VxProgress (0.1 + 0.8 * $i / $want.Count) ('Setze zurück: ' + $w)
            try {
                switch ($w) {
                    'dns' {
                        if ($sim) { Write-VxLog 'info' '[Testmodus] DNS-Zwischenspeicher leeren nur vermerkt' }
                        else { try { Clear-DnsClientCache -ErrorAction Stop } catch { $null = Invoke-VxNative -FilePath (Get-VxSystemTool 'ipconfig.exe') -Arguments @('/flushdns') -TimeoutSec 20 } }
                        [void]$done.Add('DNS-Zwischenspeicher geleert')
                    }
                    'winsock' {
                        Add-VxJournalEntry $J ([ordered]@{ op = 'cmd'; id = 'winsock-reset'; restorable = $false })
                        if ($sim) { Write-VxLog 'info' '[Testmodus] Winsock-Reset nur vermerkt' }
                        else { $r = Invoke-VxNative -FilePath (Get-VxSystemTool 'netsh.exe') -Arguments @('winsock', 'reset') -TimeoutSec 60; if ($r.ExitCode -ne 0) { throw ('netsh winsock reset: ' + ($r.Output + $r.Error).Trim()) } }
                        $needsReboot = $true; [void]$done.Add('Winsock zurückgesetzt')
                    }
                    'ip' {
                        Add-VxJournalEntry $J ([ordered]@{ op = 'cmd'; id = 'ip-reset'; restorable = $false })
                        if ($sim) { Write-VxLog 'info' '[Testmodus] TCP/IP-Reset nur vermerkt' }
                        else { $r2 = Invoke-VxNative -FilePath (Get-VxSystemTool 'netsh.exe') -Arguments @('int', 'ip', 'reset') -TimeoutSec 60; if ($r2.ExitCode -ne 0) { throw ('netsh int ip reset: ' + ($r2.Output + $r2.Error).Trim()) } }
                        $needsReboot = $true; [void]$done.Add('TCP/IP zurückgesetzt')
                    }
                    'hosts' {
                        if (Set-VxNetHostsJ $J ([string]$d.hostsDefault)) { [void]$done.Add('hosts-Datei auf Windows-Standard (alte Datei über „Rückgängig“ zurückholbar)') } else { [void]$done.Add('hosts-Datei war schon Standard') }
                    }
                }
            } catch { [void]$errors.Add(('{0}: {1}' -f $w, $_.Exception.Message)); Write-VxLog 'error' $_.Exception.Message }
        }
    } finally {
        $backupId = Complete-VxJournal $J
        if ($needsReboot) { Add-VxNeeds 'reboot' }
        Save-VxState
        Save-VxSim
    }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ done = $done.ToArray(); errors = $errors.ToArray(); needsReboot = $needsReboot; backupId = $backupId }
}

# ================================================================== /api/net/*

function Invoke-VxNetApi($Context, [string]$Method, [string]$Path) {
    $req = $Context.Request
    if ($Method -eq 'GET' -and $Path -eq '/api/net/state') { Send-VxJson $Context 200 (Get-VxNetStateDto); return $true }
    if ($Method -eq 'GET' -and $Path -eq '/api/net/probe') {
        try { Send-VxJson $Context 200 (Invoke-VxNetProbe ([string]$req.QueryString['target']) ([string]$req.QueryString['mode'])) }
        catch { Send-VxError $Context 400 $_.Exception.Message }
        return $true
    }
    if ($Method -eq 'GET' -and $Path -eq '/api/net/history') { Send-VxJson $Context 200 ([ordered]@{ items = @(Get-VxNetHistory) }); return $true }
    if ($Method -eq 'DELETE' -and $Path -eq '/api/net/history') { Clear-VxNetHistory; Send-VxJson $Context 200 ([ordered]@{ ok = $true }); return $true }
    return $false
}
