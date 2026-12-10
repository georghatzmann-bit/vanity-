<#
.SYNOPSIS
  Strict validation of the VELOX data files (data/categories.json, data/tweaks/*.json,
  data/presets.json, data/detweak.json, data/bios/recommendations.json) against docs/ARCHITECTURE.md
  sections 3-5 and "BIOS-Optimierer".

.EXAMPLE
  pwsh tools/Validate-Catalog.ps1                 # validate everything, exit 1 on errors
  pwsh tools/Validate-Catalog.ps1 -File data/tweaks/gaming.json
  pwsh tools/Validate-Catalog.ps1 -AllowMissing   # presets/detweak may not exist yet

  Works on Windows PowerShell 5.1 and pwsh 7.
#>
param(
    [string]$DataDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'data'),
    [string]$File = '',
    [switch]$AllowMissing,
    [switch]$Quiet
)

$script:Errors = New-Object System.Collections.Generic.List[string]
$script:Warnings = New-Object System.Collections.Generic.List[string]

function Add-Err([string]$where, [string]$msg) { $script:Errors.Add("ERROR  ${where}: $msg") }
function Add-Warn([string]$where, [string]$msg) { $script:Warnings.Add("WARN   ${where}: $msg") }

function Read-JsonFile([string]$path) {
    try {
        $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
        $bytes = [IO.File]::ReadAllBytes($path)
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
            Add-Err $path 'JSON files must be UTF-8 WITHOUT BOM'
        }
        return ($text | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        Add-Err $path ("invalid JSON: " + $_.Exception.Message)
        return $null
    }
}

function Has-Prop($obj, [string]$name) {
    if ($null -eq $obj) { return $false }
    return ($null -ne $obj.PSObject.Properties[$name])
}

function Get-Prop($obj, [string]$name) {
    if (Has-Prop $obj $name) { return $obj.PSObject.Properties[$name].Value }
    return $null
}

function Test-IsInt($v) {
    return ($v -is [int] -or $v -is [long] -or $v -is [int16] -or $v -is [byte] -or $v -is [uint32] -or $v -is [uint64] -or $v -is [int64] -or ($v -is [double] -and [math]::Floor($v) -eq $v) -or ($v -is [decimal] -and [math]::Floor($v) -eq $v))
}

function Test-IsAscii([string]$s) {
    foreach ($ch in $s.ToCharArray()) { if ([int]$ch -gt 127) { return $false } }
    return $true
}

$TagVocab = @('fps','latency','input','stutter','network','ping','privacy','telemetry','ads','ai','bloat',
    'battery','laptop-bad','desktop','ssd','hdd','nvidia','amd','intel','streaming','security-off','ui',
    'explorer','cleanup','repair','boot','storage','memory','audio','update','compat','fivem','gta',
    'competitive','quality-of-life')
$Kinds = @('toggle','action','remove')
$Risks = @('safe','moderate','risky')
$Needs = @('none','explorer','logoff','reboot')
$RegKinds = @('DWord','QWord','String','ExpandString','MultiString','Binary')
$StartTypes = @('Automatic','AutomaticDelayed','Manual','Disabled')
$WhenKeys = @('os','minBuild','maxBuild','formFactor','gpuVendor','cpuVendor','systemDisk','minRamGB','maxRamGB','service','package')
$ActionTypes = @('reg','regkey','service','task','bcd','powerplan','powersetting','feature','appx','clean','ps','tool')
# Long-running Windows tools a 'tool' action may name - the same list as Get-VxToolIds in core/Clean.ps1.
$ToolIds = @('dism-scanhealth','dism-restorehealth','dism-component-cleanup','dism-component-resetbase','sfc-scannow','chkdsk-scan','cleanmgr-windows-old')
$CleanTiers = @('quick','deep','optin')
# %TOKENS% a clean/measure path may use (core/Clean.ps1 Get-VxCleanVars); %RECYCLEBIN% only at the start.
$CleanTokens = @('TEMP','TMP','LOCALAPPDATA','APPDATA','USERPROFILE','LOCALLOW','SYSTEMDRIVE','WINDIR','SYSTEMROOT','PROGRAMDATA','PROGRAMFILES','PROGRAMFILES(X86)','STEAM','RECYCLEBIN')

# Things that must never be disabled / removed (ARCHITECTURE.md section 3).
$ProtectedServices = @('appxsvc','staterepository','cryptsvc','bfe','dhcp','dnscache','rpcss','audiosrv',
    'winmgmt','eventlog','windefend','mpssvc','wuauserv','bits','trustedinstaller','profsvc','schedule',
    'power','plugplay','lsm','wscsvc','sense','securityhealthservice','wdnissvc','samss','lanmanworkstation',
    'nsi','netprofm','nlasvc','coremessagingregistrar','dcomlaunch','brokerinfrastructure','systemeventsbroker',
    'usermanager','gpsvc','camsvc','keyiso','vaultsvc','audioendpointbuilder','wlansvc','themes')
$ProtectedPackages = @('microsoft.windowsstore','microsoft.desktopappinstaller','microsoft.vclibs',
    'microsoft.ui.xaml','microsoft.net.native','microsoft.xboxidentityprovider','microsoft.webview2',
    'microsoft.windowsappruntime','microsoft.storepurchaseapp','microsoft.secHealthui','microsoft.windows.shellexperiencehost',
    'microsoft.windows.startmenuexperiencehost','microsoft.aad.brokerplugin','microsoft.accountscontrol',
    'microsoft.windows.cloudexperiencehost','microsoft.lockapp','microsoft.windowsterminal','microsoft.windowsnotepad',
    'microsoft.windowscalculator','microsoft.windows.photos','microsoft.paint','microsoft.hevcvideoextension',
    'microsoft.vp9videoextensions','microsoft.webmediaextensions','microsoft.webpimageextension',
    'microsoft.heifimageextension','microsoft.rawimageextension','microsoft.avcencodervideoextension','microsoft.services.store.engagement')
$ForbiddenRegNames = @('disableantispyware','disablerealtimemonitoring','enablelua','enablefirewall','tamperprotection',
    'noautoupdate','disablewindowsupdateaccess','pagingfiles')

$RiskRank = @{ 'safe' = 0; 'moderate' = 1; 'risky' = 2 }

# ---------------------------------------------------------------- categories
$catFile = Join-Path $DataDir 'categories.json'
$CategoryIds = @()
if (Test-Path $catFile) {
    $cats = Read-JsonFile $catFile
    if ($cats) {
        foreach ($c in @($cats.categories)) {
            foreach ($f in @('id','name','desc','icon','order')) {
                if (-not (Has-Prop $c $f)) { Add-Err $catFile "category missing '$f'" }
            }
            $CategoryIds += [string]$c.id
        }
    }
} else {
    Add-Err $catFile 'missing'
}

# ---------------------------------------------------------------- value checks
function Test-RegValue([string]$where, [string]$kind, $v, [string]$field) {
    if ($null -eq $v) { return }
    switch ($kind) {
        'DWord' {
            if (-not (Test-IsInt $v)) { Add-Err $where "$field must be an integer for DWord"; return }
            if ([double]$v -lt 0 -or [double]$v -gt 4294967295) { Add-Err $where "$field out of DWord range (0..4294967295)" }
        }
        'QWord' {
            if (-not (Test-IsInt $v)) { Add-Err $where "$field must be an integer for QWord" }
        }
        'String' { if (-not ($v -is [string])) { Add-Err $where "$field must be a string" } }
        'ExpandString' { if (-not ($v -is [string])) { Add-Err $where "$field must be a string" } }
        'MultiString' {
            $arr = @($v)
            if (-not ($v -is [array]) -and -not ($v -is [string])) { Add-Err $where "$field must be an array of strings" }
            foreach ($x in $arr) { if (-not ($x -is [string])) { Add-Err $where "$field must contain strings only" } }
        }
        'Binary' {
            if (-not ($v -is [string]) -or ($v -notmatch '^([0-9A-Fa-f]{2})*$')) { Add-Err $where "$field must be an even-length hex string for Binary" }
        }
    }
}

function Test-RegPath([string]$where, $path) {
    if (-not ($path -is [string]) -or [string]::IsNullOrWhiteSpace($path)) { Add-Err $where 'path missing'; return }
    if ($path -notmatch '^(HKLM|HKCU|HKCR|HKU|HKCC)\\') { Add-Err $where "path must start with HKLM\, HKCU\, HKCR\, HKU\ or HKCC\ (got '$path')" }
    if ($path -match '\\\\') { Add-Err $where "path contains an empty segment: '$path'" }
    if ($path.EndsWith('\')) { Add-Err $where "path must not end with a backslash: '$path'" }
    if ($path -match '^HK[A-Z]+:') { Add-Err $where "use HKLM\..., not the PowerShell drive form: '$path'" }
    $stars = ([regex]::Matches($path, '(^|\\)\*(\\|$)')).Count
    if ($stars -gt 1) { Add-Err $where "at most one '*' segment allowed: '$path'" }
    if ($path -match '[^\\]\*|\*[^\\]') { Add-Err $where "'*' must be a whole segment: '$path'" }
}

$RegIndex = @{}   # "path|name" (lower) -> tweak id, to find conflicting tweaks
$SeenIds = @{}
$AllTweaks = @{}

# Clean and measure paths: %TOKENS% from the list, absolute after expansion, at most ONE wildcard
# segment before the last one (it only ever matches real folders - every browser profile, every
# user's Temp), never a drive / Windows root.
function Test-CleanPath([string]$w, [string]$ps) {
    if ([string]::IsNullOrWhiteSpace($ps)) { Add-Err $w 'empty clean path'; return }
    if ($ps -match '^[A-Za-z]:\\?$' -or $ps -match '^(?i)%(SystemDrive|WINDIR|SystemRoot|USERPROFILE|LOCALAPPDATA|APPDATA|PROGRAMDATA|ProgramFiles|ProgramFiles\(x86\)|LOCALLOW)%\\?\*?$') { Add-Err $w "refusing to clean a drive/Windows/profile root: '$ps'" }
    if ($ps -match '\.\.') { Add-Err $w "'..' is not allowed: '$ps'" }
    foreach ($m in [regex]::Matches($ps, '%([^%]+)%')) {
        if ($CleanTokens -notcontains $m.Groups[1].Value.ToUpperInvariant()) { Add-Err $w "unknown token '%$($m.Groups[1].Value)%' in '$ps'" }
    }
    if ($ps -match '(?i)%RECYCLEBIN%' -and $ps -notmatch '^(?i)%RECYCLEBIN%\\') { Add-Err $w "%RECYCLEBIN% only at the start: '$ps'" }
    if ($ps -notmatch '^%[^%]+%' -and $ps -notmatch '^[A-Za-z]:\\') { Add-Err $w "path must start with a %TOKEN% or a drive: '$ps'" }
    $segs = $ps -split '\\'
    $mid = 0
    for ($i = 0; $i -lt $segs.Count - 1; $i++) {
        if ($segs[$i] -match '[\*\?]') {
            $mid++
            if ($i -lt 2) { Add-Err $w "a wildcard folder needs at least one fixed folder before it: '$ps'" }
        }
    }
    if ($mid -gt 1) { Add-Err $w "at most one wildcard folder before the last segment: '$ps'" }
}

function Test-MeasureAndTimeout([string]$w, $a) {
    if (Has-Prop $a 'measure') {
        $ms = @(Get-Prop $a 'measure')
        if ($ms.Count -eq 0) { Add-Err $w "'measure' must be a non-empty array of paths" }
        foreach ($p in $ms) { Test-CleanPath $w ([string]$p) }
    }
    if (Has-Prop $a 'timeoutSec') {
        $to = Get-Prop $a 'timeoutSec'
        if (-not (Test-IsInt $to) -or [int]$to -lt 30 -or [int]$to -gt 14400) { Add-Err $w "'timeoutSec' must be an integer 30..14400" }
    }
}

function Test-Action([string]$where, $a, $tweak, [string]$tkind) {
    $type = [string](Get-Prop $a 'type')
    if ($ActionTypes -notcontains $type) { Add-Err $where "unknown action type '$type'"; return }
    $w = "$where [$type]"
    switch ($type) {
        'reg' {
            Test-RegPath $w (Get-Prop $a 'path')
            if (-not (Has-Prop $a 'name')) { Add-Err $w "'name' missing (use \"\" for the default value)" }
            $kind = [string](Get-Prop $a 'kind')
            if ($RegKinds -notcontains $kind) { Add-Err $w "kind must be one of $($RegKinds -join ', ') (got '$kind')" }
            if (-not (Has-Prop $a 'value')) { Add-Err $w "'value' missing" }
            if ($null -eq (Get-Prop $a 'value')) { Add-Err $w "'value' must not be null (to delete a value, apply=delete is not supported; model it as regkey or ps)" }
            if (-not (Has-Prop $a 'default')) { Add-Err $w "'default' missing (null = value absent on a clean install)" }
            Test-RegValue $w $kind (Get-Prop $a 'value') 'value'
            Test-RegValue $w $kind (Get-Prop $a 'default') 'default'
            if (Has-Prop $a 'defaultWin11') { Test-RegValue $w $kind (Get-Prop $a 'defaultWin11') 'defaultWin11' }
            if ((Has-Prop $a 'onlyExisting') -and -not ((Get-Prop $a 'onlyExisting') -is [bool])) { Add-Err $w 'onlyExisting must be boolean' }
            $val = Get-Prop $a 'value'; $def = Get-Prop $a 'default'
            if ($null -ne $def -and ((ConvertTo-Json -InputObject $val -Compress) -eq (ConvertTo-Json -InputObject $def -Compress))) {
                Add-Err $w "value equals default - the tweak would do nothing on a clean install"
            }
            $nm = [string](Get-Prop $a 'name')
            if ($ForbiddenRegNames -contains $nm.ToLowerInvariant()) { Add-Err $w "registry value '$nm' is on the never-touch list" }
            $key = (([string](Get-Prop $a 'path')) + '|' + $nm).ToLowerInvariant()
            if ($RegIndex.ContainsKey($key) -and $RegIndex[$key] -ne $tweak.id) {
                Add-Err $w "registry value already used by tweak '$($RegIndex[$key])' - two tweaks must not fight over one value"
            } elseif ($RegIndex.ContainsKey($key) -and $RegIndex[$key] -eq $tweak.id) {
                Add-Err $w "registry value appears twice in the same tweak"
            } else { $RegIndex[$key] = $tweak.id }
        }
        'regkey' {
            Test-RegPath $w (Get-Prop $a 'path')
            if (-not ((Get-Prop $a 'present') -is [bool])) { Add-Err $w "'present' must be boolean" }
            if (-not ((Get-Prop $a 'default') -is [bool])) { Add-Err $w "'default' must be boolean" }
            if ((Get-Prop $a 'present') -eq (Get-Prop $a 'default')) { Add-Err $w 'present equals default' }
        }
        'service' {
            $n = [string](Get-Prop $a 'name')
            if ([string]::IsNullOrWhiteSpace($n)) { Add-Err $w "'name' missing" }
            $s = [string](Get-Prop $a 'start'); $d = [string](Get-Prop $a 'default')
            if ($StartTypes -notcontains $s) { Add-Err $w "start must be one of $($StartTypes -join ', ')" }
            if ($StartTypes -notcontains $d) { Add-Err $w "default must be one of $($StartTypes -join ', ')" }
            if ($s -eq $d) { Add-Err $w 'start equals default' }
            if ($ProtectedServices -contains $n.ToLowerInvariant() -and ($s -eq 'Disabled' -or $s -eq 'Manual')) {
                Add-Err $w "service '$n' is protected and must not be disabled"
            }
            if ((Has-Prop $a 'defaultWin11') -and ($StartTypes -notcontains [string](Get-Prop $a 'defaultWin11'))) { Add-Err $w 'defaultWin11 invalid' }
        }
        'task' {
            $p = [string](Get-Prop $a 'path')
            if (-not $p.StartsWith('\')) { Add-Err $w "task path must start with '\' (full path incl. task name)" }
            if (-not ((Get-Prop $a 'enabled') -is [bool])) { Add-Err $w "'enabled' must be boolean" }
            if (-not ((Get-Prop $a 'default') -is [bool])) { Add-Err $w "'default' must be boolean" }
            if ((Get-Prop $a 'enabled') -eq (Get-Prop $a 'default')) { Add-Err $w 'enabled equals default' }
        }
        'bcd' {
            if (-not ((Get-Prop $a 'name') -is [string])) { Add-Err $w "'name' must be a string" }
            if (-not ((Get-Prop $a 'value') -is [string])) { Add-Err $w "'value' must be a string" }
            if (-not (Has-Prop $a 'default')) { Add-Err $w "'default' missing (null = deletevalue)" }
            $n = ([string](Get-Prop $a 'name')).ToLowerInvariant()
            if ($n -eq 'nx' -and ([string](Get-Prop $a 'value')) -match 'alwaysoff') { Add-Err $w 'disabling DEP is forbidden' }
        }
        'powerplan' {
            if (@('ultimate','high','balanced') -notcontains [string](Get-Prop $a 'plan')) { Add-Err $w 'plan must be ultimate|high|balanced' }
            if (@('ultimate','high','balanced') -notcontains [string](Get-Prop $a 'default')) { Add-Err $w 'default must be ultimate|high|balanced' }
        }
        'powersetting' {
            foreach ($f in @('subgroup','setting')) { if (-not ((Get-Prop $a $f) -is [string])) { Add-Err $w "'$f' must be a string" } }
            if (-not (Test-IsInt (Get-Prop $a 'ac'))) { Add-Err $w "'ac' must be an integer" }
            if ((Has-Prop $a 'dc') -and $null -ne (Get-Prop $a 'dc') -and -not (Test-IsInt (Get-Prop $a 'dc'))) { Add-Err $w "'dc' must be an integer or null" }
            $d = Get-Prop $a 'default'
            if ($null -eq $d -or -not (Has-Prop $d 'ac')) { Add-Err $w "'default' must be an object { ac, dc }" }
        }
        'feature' {
            if (-not ((Get-Prop $a 'name') -is [string])) { Add-Err $w "'name' must be a string" }
            if (-not ((Get-Prop $a 'enabled') -is [bool])) { Add-Err $w "'enabled' must be boolean" }
            if (-not ((Get-Prop $a 'default') -is [bool])) { Add-Err $w "'default' must be boolean" }
        }
        'appx' {
            $p = [string](Get-Prop $a 'package')
            if ([string]::IsNullOrWhiteSpace($p)) { Add-Err $w "'package' missing" }
            foreach ($pp in $ProtectedPackages) { if ($p.ToLowerInvariant().StartsWith($pp.ToLowerInvariant())) { Add-Err $w "package '$p' is protected" } }
            if ($tkind -ne 'remove') { Add-Err $w "appx actions require kind 'remove'" }
        }
        'clean' {
            $paths = @(Get-Prop $a 'paths')
            if ($paths.Count -eq 0) { Add-Err $w "'paths' must be a non-empty array" }
            foreach ($p in $paths) { Test-CleanPath $w ([string]$p) }
            if ($tkind -ne 'action') { Add-Err $w "clean actions require kind 'action'" }
            if (Has-Prop $a 'closeApps') {
                $ca = @(Get-Prop $a 'closeApps')
                if ($ca.Count -eq 0) { Add-Err $w "'closeApps' must be a non-empty array of process names" }
                foreach ($n in $ca) { if (-not ($n -is [string]) -or [string]$n -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,40}$' -or [string]$n -match '(?i)\.exe$') { Add-Err $w "closeApps: '$n' must be a process name without .exe" } }
            }
            foreach ($f in @('keep','stopServices')) { if ((Has-Prop $a $f) -and @(Get-Prop $a $f).Count -eq 0) { Add-Err $w "'$f' must be a non-empty array when present" } }
            if (Has-Prop $a 'minAgeHours') {
                $mh = Get-Prop $a 'minAgeHours'
                if (-not (Test-IsInt $mh) -or [int]$mh -lt 1 -or [int]$mh -gt 720) { Add-Err $w "'minAgeHours' must be an integer 1..720" }
            }
        }
        'tool' {
            $tl = [string](Get-Prop $a 'tool')
            if ($ToolIds -notcontains $tl) { Add-Err $w "unknown tool '$tl' (allowed: $($ToolIds -join ', '))" }
            if ($tkind -ne 'action') { Add-Err $w "tool actions require kind 'action'" }
            Test-MeasureAndTimeout $w $a
        }
        'ps' {
            $ap = Get-Prop $a 'apply'
            if (-not ($ap -is [string]) -or [string]::IsNullOrWhiteSpace($ap)) { Add-Err $w "'apply' script missing" }
            foreach ($f in @('apply','revert','detect')) {
                $s = Get-Prop $a $f
                if ($null -ne $s) {
                    if (-not ($s -is [string])) { Add-Err $w "'$f' must be a string or null" }
                    elseif (-not (Test-IsAscii $s)) { Add-Err $w "'$f' script must be ASCII" }
                    else {
                        $tokens = $null; $perr = $null
                        [void][System.Management.Automation.Language.Parser]::ParseInput($s, [ref]$tokens, [ref]$perr)
                        if ($perr -and $perr.Count -gt 0) { Add-Err $w "'$f' does not parse: $($perr[0].Message)" }
                        if ($s -match '\?\?|\?\.|&&|\|\|') { Add-Err $w "'$f' uses PowerShell 7-only syntax" }
                    }
                }
            }
            if ($tkind -eq 'toggle' -and [string]::IsNullOrWhiteSpace([string](Get-Prop $a 'revert'))) { Add-Err $w "toggle tweaks need a 'revert' script" }
            if ($tkind -ne 'action' -and ((Has-Prop $a 'measure') -or (Has-Prop $a 'timeoutSec'))) { Add-Err $w "'measure'/'timeoutSec' only for kind 'action'" }
            Test-MeasureAndTimeout $w $a
            if ($tkind -eq 'toggle' -and -not (Has-Prop $a 'detect')) { Add-Warn $w "no 'detect' script - status will be 'unknown'" }
        }
    }
}

function Test-Tweak([string]$file, [string]$category, $t) {
    $id = [string](Get-Prop $t 'id')
    $where = "$file :: $id"
    if ($id -notmatch '^[a-z0-9]+(\.[a-z0-9-]+)+$') { Add-Err $where "id must match ^[a-z0-9]+(\.[a-z0-9-]+)+$" }
    if (-not $id.StartsWith("$category.")) { Add-Err $where "id must start with '$category.'" }
    if ($SeenIds.ContainsKey($id)) { Add-Err $where "duplicate id (also in $($SeenIds[$id]))" } else { $SeenIds[$id] = $file }
    $AllTweaks[$id] = $t

    $name = [string](Get-Prop $t 'name'); $desc = [string](Get-Prop $t 'desc')
    if ([string]::IsNullOrWhiteSpace($name)) { Add-Err $where 'name missing' } elseif ($name.Length -gt 60) { Add-Err $where "name longer than 60 chars ($($name.Length))" }
    if ([string]::IsNullOrWhiteSpace($desc)) { Add-Err $where 'desc missing' } elseif ($desc.Length -gt 150) { Add-Err $where "desc longer than 150 chars ($($desc.Length))" }
    $info = Get-Prop $t 'info'
    if ($null -ne $info -and ([string]$info).Length -gt 500) { Add-Err $where 'info longer than 500 chars' }
    $kind = 'toggle'; if (Has-Prop $t 'kind') { $kind = [string](Get-Prop $t 'kind') }
    # sources (VELOX 4.1): where the claim comes from - 1..4 links {title, url}, https only; shown in the details of the row
    if (Has-Prop $t 'sources') {
        $srcList = @(Get-Prop $t 'sources')
        if ($srcList.Count -lt 1 -or $srcList.Count -gt 4) { Add-Err $where "sources must hold 1..4 links" }
        foreach ($sr in $srcList) {
            $stt = [string](Get-Prop $sr 'title'); $sru = [string](Get-Prop $sr 'url')
            if ([string]::IsNullOrWhiteSpace($stt) -or $stt.Length -gt 100) { Add-Err $where "source title must be 1..100 chars" }
            if ($sru -notmatch '^https://[^\s]+$' -or $sru.Length -gt 300) { Add-Err $where "source url must be an https link (got '$sru')" }
        }
        if ($kind -ne 'toggle') { Add-Err $where "sources only for toggles" }
    }
    # situational: only for a specific problem - the advisors pick it only when the user's own text asks for it
    if ((Has-Prop $t 'situational') -and -not ((Get-Prop $t 'situational') -is [bool])) { Add-Err $where 'situational must be boolean' }
    if ((Get-Prop $t 'situational') -eq $true -and $kind -ne 'toggle') { Add-Err $where 'situational only makes sense for toggles' }
    if ($Kinds -notcontains $kind) { Add-Err $where "kind must be toggle|action|remove" }
    $impact = Get-Prop $t 'impact'
    if (-not (Test-IsInt $impact) -or [int]$impact -lt 1 -or [int]$impact -gt 3) { Add-Err $where 'impact must be 1, 2 or 3' }
    $risk = [string](Get-Prop $t 'risk')
    if ($Risks -notcontains $risk) { Add-Err $where 'risk must be safe|moderate|risky' }
    $warning = Get-Prop $t 'warning'
    if ($risk -eq 'risky' -and [string]::IsNullOrWhiteSpace([string]$warning)) { Add-Err $where 'risky tweaks need a warning' }
    if ($risk -eq 'moderate' -and [string]::IsNullOrWhiteSpace([string]$warning)) { Add-Warn $where 'moderate tweak without warning' }
    if ($null -ne $warning -and ([string]$warning).Length -gt 200) { Add-Err $where 'warning longer than 200 chars' }
    if ($Needs -notcontains [string](Get-Prop $t 'needs')) { Add-Err $where 'needs must be none|explorer|logoff|reboot' }
    $tags = @(Get-Prop $t 'tags')
    if ($tags.Count -eq 0) { Add-Err $where 'tags must be a non-empty array' }
    foreach ($tg in $tags) { if ($TagVocab -notcontains [string]$tg) { Add-Err $where "unknown tag '$tg'" } }
    if ($tags -contains 'security-off' -and $risk -ne 'risky') { Add-Err $where "tag 'security-off' requires risk 'risky'" }
    if ($category -eq 'security' -and $risk -eq 'safe') { Add-Warn $where 'safe tweak in the security (expert) category' }

    if (Has-Prop $t 'when') {
        $when = Get-Prop $t 'when'
        foreach ($p in $when.PSObject.Properties) {
            if ($WhenKeys -notcontains $p.Name) { Add-Err $where "unknown 'when' key '$($p.Name)'" }
        }
        if ((Has-Prop $when 'os') -and @('win10','win11') -notcontains [string]$when.os) { Add-Err $where "when.os must be win10|win11" }
        if ((Has-Prop $when 'formFactor') -and @('desktop','laptop') -notcontains [string]$when.formFactor) { Add-Err $where "when.formFactor must be desktop|laptop" }
        if ((Has-Prop $when 'gpuVendor') -and @('nvidia','amd','intel') -notcontains [string]$when.gpuVendor) { Add-Err $where "when.gpuVendor must be nvidia|amd|intel" }
        if ((Has-Prop $when 'cpuVendor') -and @('intel','amd') -notcontains [string]$when.cpuVendor) { Add-Err $where "when.cpuVendor must be intel|amd" }
        if ((Has-Prop $when 'systemDisk') -and @('ssd','hdd') -notcontains [string]$when.systemDisk) { Add-Err $where "when.systemDisk must be ssd|hdd" }
        foreach ($k in @('minBuild','maxBuild','minRamGB','maxRamGB')) { if ((Has-Prop $when $k) -and -not (Test-IsInt (Get-Prop $when $k))) { Add-Err $where "when.$k must be an integer" } }
    }

    # Reinigung: tier = quick (Schnell) | deep (Gründlich) | optin (only "Alles" + explicit confirmation)
    if (Has-Prop $t 'tier') {
        $tier = [string](Get-Prop $t 'tier')
        if ($CleanTiers -notcontains $tier) { Add-Err $where "tier must be quick|deep|optin" }
        if ($kind -ne 'action') { Add-Err $where "tier only for kind 'action'" }
        if ($tier -eq 'optin' -and [string]::IsNullOrWhiteSpace([string]$warning)) { Add-Err $where "opt-in clean items need a warning (what is lost)" }
    } elseif ($category -eq 'cleanup' -and $kind -eq 'action') { Add-Err $where "cleanup actions need a tier (quick|deep|optin)" }
    if (Has-Prop $t 'duration') {
        $du = Get-Prop $t 'duration'
        if (-not ($du -is [string]) -or [string]::IsNullOrWhiteSpace($du) -or ([string]$du).Length -gt 40) { Add-Err $where "duration must be a short text (<= 40 chars), e.g. '5–30 Min.'" }
        if ($kind -ne 'action') { Add-Err $where "duration only for kind 'action'" }
    }

    $actions = @(Get-Prop $t 'actions')
    if ($actions.Count -eq 0) { Add-Err $where 'actions must be a non-empty array' }
    $i = 0
    foreach ($a in $actions) {
        Test-Action "$where actions[$i]" $a $t $kind
        $type = [string](Get-Prop $a 'type')
        if ($kind -eq 'toggle' -and @('appx','clean') -contains $type) { Add-Err $where "toggle tweaks must not contain '$type' actions" }
        if ($kind -eq 'action' -and @('clean','ps','tool') -notcontains $type) { Add-Err $where "action tweaks may only contain clean/ps/tool actions" }
        if ($kind -ne 'action' -and $type -eq 'tool') { Add-Err $where "tool actions require kind 'action'" }
        if ($kind -eq 'remove' -and $type -ne 'appx') { Add-Err $where "remove tweaks may only contain appx actions" }
        $i++
    }
}

# ---------------------------------------------------------------- tweak files
$tweakDir = Join-Path $DataDir 'tweaks'
$files = @()
if ($File) {
    $files = @(Get-Item -LiteralPath $File)
    # Load the other files too so cross-file duplicates are found, but only report the chosen one fully.
} else {
    $files = @(Get-ChildItem -Path $tweakDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name)
}
$others = @()
if ($File) {
    $full = (Resolve-Path -LiteralPath $File).Path
    $others = @(Get-ChildItem -Path $tweakDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $full } | Sort-Object Name)
}
if ($files.Count -eq 0) { Add-Err $tweakDir 'no tweak files found' }

foreach ($f in @($others + $files)) {
    $doc = Read-JsonFile $f.FullName
    if (-not $doc) { continue }
    $expected = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    $cat = [string](Get-Prop $doc 'category')
    if ($cat -ne $expected) { Add-Err $f.Name "category '$cat' must equal the file name '$expected'" }
    if ($CategoryIds.Count -gt 0 -and $CategoryIds -notcontains $cat) { Add-Err $f.Name "category '$cat' is not in categories.json" }
    $tw = @(Get-Prop $doc 'tweaks')
    if ($tw.Count -eq 0) { Add-Err $f.Name "'tweaks' must be a non-empty array" }
    foreach ($t in $tw) { Test-Tweak $f.Name $cat $t }
}

# ---------------------------------------------------------------- presets (schema 2: bases + add-ons)
# Presets & KI: data/presets.json is a construction kit. "base" entries are strict supersets of their
# "extends" parent (one root, the safest), "addon" entries add tweaks and/or remove ("removes") ones
# that do not fit them. A preset the user builds = one base + any add-ons:
#   (base.ids + addon.ids, in that order) minus every selected addon's removes.
# Every claim the data makes is proven here: supersets, "keine riskanten", laptop safety, what an
# add-on removes, the keeps/loses features (data "features": a breaker tweak in a set = that feature
# is lost), words in the descriptions, X3D notes, maxRisk, and that no base, add-on or combination
# contains two conflicting tweaks (same target, or the same "exclusive" group of the catalog).
function Get-Arr($o, [string]$n) { return @(@(Get-Prop $o $n) | Where-Object { $null -ne $_ }) }
$AdvisorGoals = @('gaming', 'competitive', 'balanced', 'privacy', 'laptop', 'streaming', 'fivem')

# Target keys two tweaks must never share (= Get-VxTweakTargetKeys in core/Advisor.ps1).
function Get-TargetKeys($t) {
    $keys = @()
    foreach ($a in @(Get-Arr $t 'actions')) {
        switch ([string](Get-Prop $a 'type')) {
            'powerplan' { $keys += 'powerplan' }
            'service' { $keys += ('svc|' + ([string]$a.name).ToLowerInvariant()) }
            'bcd' { $keys += ('bcd|' + ([string]$a.name).ToLowerInvariant()) }
            'powersetting' { $keys += ('pws|' + ([string]$a.subgroup + '|' + [string]$a.setting).ToLowerInvariant()) }
            'reg' { $keys += ('reg|' + ([string]$a.path + '|' + [string]$a.name).ToLowerInvariant()) }
        }
    }
    $ex = [string](Get-Prop $t 'exclusive')
    if ($ex) { $keys += ('x|' + $ex) }
    return $keys
}

# Ryzen X3D with two chiplets: power plans, core parking and every tweak whose text names X3D
# (= Test-VxX3dHostile in core/Advisor.ps1).
function Test-X3dHostile($t) {
    foreach ($a in @(Get-Arr $t 'actions')) {
        $type = [string](Get-Prop $a 'type')
        if ($type -eq 'powerplan') { return $true }
        if ($type -eq 'powersetting' -and @('0cc5b647-c1df-4637-891a-dec35c318583', 'ea062031-0e34-4ff1-9b6d-eb1059334028') -contains ([string](Get-Prop $a 'setting')).ToLowerInvariant()) { return $true }
    }
    return (([string](Get-Prop $t 'warning') + ' ' + [string](Get-Prop $t 'info')) -match 'X3D')
}

# Returns the first conflicting pair in a list of tweak ids as text, or $null.
function Find-Conflict([string[]]$idsOf) {
    $claimed = @{}
    foreach ($id in $idsOf) {
        if (-not $AllTweaks.ContainsKey($id)) { continue }
        foreach ($k in @(Get-TargetKeys $AllTweaks[$id])) {
            if ($claimed.ContainsKey($k) -and $claimed[$k] -ne $id) { return ("'{0}' und '{1}' ({2})" -f $claimed[$k], $id, $k) }
            $claimed[$k] = $id
        }
    }
    return $null
}

# the catalog side of conflicts: two toggles that share a non-registry target (power plan,
# service, BCD value, power setting) must be declared mutually exclusive with the same "exclusive"
# group, so the advisors, the KI plans and the presets keep them apart (registry values are
# already unique per tweak, see "two tweaks must not fight over one value")
$exGroups = @{}
$shared = @{}
foreach ($id in @($AllTweaks.Keys | Sort-Object)) {
    $t = $AllTweaks[$id]
    $ex = [string](Get-Prop $t 'exclusive')
    if (Has-Prop $t 'exclusive') {
        if ($ex -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err "tweaks :: $id" "exclusive must be a lower-case group name (got '$ex')" }
        $tk = 'toggle'; if (Has-Prop $t 'kind') { $tk = [string]$t.kind }
        if ($tk -ne 'toggle') { Add-Err "tweaks :: $id" 'exclusive only makes sense for toggles' }
        if (-not $exGroups.ContainsKey($ex)) { $exGroups[$ex] = New-Object System.Collections.Generic.List[string] }
        $exGroups[$ex].Add($id)
    }
    foreach ($k in @(Get-TargetKeys $t | Where-Object { $_ -notmatch '^(reg|x)\|' } | Select-Object -Unique)) {
        if (-not $shared.ContainsKey($k)) { $shared[$k] = New-Object System.Collections.Generic.List[string] }
        $shared[$k].Add($id)
    }
}
foreach ($g in @($exGroups.Keys)) { if ($exGroups[$g].Count -lt 2) { Add-Err "tweaks :: $($exGroups[$g][0])" "exclusive group '$g' has only one member" } }
if (-not $File) {
    foreach ($k in @($shared.Keys)) {
        $list = $shared[$k]
        for ($i = 0; $i -lt $list.Count; $i++) {
            for ($j = $i + 1; $j -lt $list.Count; $j++) {
                $a = [string](Get-Prop $AllTweaks[$list[$i]] 'exclusive'); $b = [string](Get-Prop $AllTweaks[$list[$j]] 'exclusive')
                if (-not $a -or $a -ne $b) { Add-Err "tweaks :: $($list[$i])" "shares '$k' with '$($list[$j])' - give both the same 'exclusive' group" }
            }
        }
    }
}

$presetFile = Join-Path $DataDir 'presets.json'
if (Test-Path $presetFile) {
    $pd = Read-JsonFile $presetFile
    if ($null -ne $pd) {
        if ([string](Get-Prop $pd 'version') -ne '2') { Add-Err 'presets.json' "version must be 2 (bases + add-ons, docs/ARCHITECTURE.md section 4)" }
        # features: the claims a preset can make ("keeps" = no breaker inside, "loses" = one is)
        $Features = @{}
        $fd = Get-Prop $pd 'features'
        if ($null -ne $fd) {
            foreach ($fp in @($fd.PSObject.Properties)) {
                $fw = "presets.json :: features.$($fp.Name)"
                if ($fp.Name -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err $fw 'feature id must be lower-case words with -' }
                $f = $fp.Value
                foreach ($k in @('keep', 'lose')) {
                    $s = Get-Prop $f $k
                    if ($null -ne $s -and ([string]::IsNullOrWhiteSpace([string]$s) -or ([string]$s).Length -gt 80)) { Add-Err $fw "'$k' must be a short text (<= 80 chars)" }
                }
                if ($null -eq (Get-Prop $f 'keep') -and $null -eq (Get-Prop $f 'lose')) { Add-Err $fw "needs 'keep' and/or 'lose' text" }
                if (@(Get-Arr $f 'words').Count -eq 0) { Add-Err $fw "'words' (how descriptions name it) must not be empty" }
                $br = @(Get-Arr $f 'breakers')
                if ($br.Count -eq 0) { Add-Err $fw "'breakers' must name at least one tweak - a claim nothing can break proves nothing" }
                foreach ($x in $br) { if (-not $File -and -not $AllTweaks.ContainsKey([string]$x)) { Add-Err $fw "unknown breaker tweak '$x'" } }
                $Features[$fp.Name] = $f
            }
        }
        $entries = @(Get-Prop $pd 'presets')
        if ($entries.Count -eq 0) { Add-Err 'presets.json' "'presets' must be a non-empty array" }
        $PE = [ordered]@{}
        $bases = New-Object System.Collections.Generic.List[string]
        $addons = New-Object System.Collections.Generic.List[string]
        foreach ($p in $entries) {
            $prid = [string](Get-Prop $p 'id')
            $pw = "presets.json :: $prid"
            foreach ($f in @('id', 'type', 'name', 'tagline', 'desc', 'icon', 'maxRisk', 'ids', 'keeps', 'loses')) { if (-not (Has-Prop $p $f)) { Add-Err $pw "missing '$f'" } }
            if ($prid -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err $pw 'id must be lower-case words with -' }
            if ($PE.Contains($prid)) { Add-Err $pw 'duplicate preset id'; continue }
            $PE[$prid] = $p
            $type = [string](Get-Prop $p 'type')
            if ($type -eq 'base') { $bases.Add($prid) } elseif ($type -eq 'addon') { $addons.Add($prid) } else { Add-Err $pw "type must be base|addon" }
            if (([string](Get-Prop $p 'name')).Length -gt 40) { Add-Err $pw 'name longer than 40 chars' }
            if (([string](Get-Prop $p 'tagline')).Length -gt 60) { Add-Err $pw 'tagline longer than 60 chars' }
            $desc = [string](Get-Prop $p 'desc')
            if ([string]::IsNullOrWhiteSpace($desc) -or $desc.Length -gt 400) { Add-Err $pw 'desc must be 1..400 chars' }
            if ($desc -match '\d+\s+(Tweaks|Änderungen)') { Add-Err $pw 'desc must not state counts - the UI shows the real number for this PC' }
            if (@('safe', 'moderate') -notcontains [string]$p.maxRisk) { Add-Err $pw 'maxRisk must be safe|moderate' }
            foreach ($fid in @(@(Get-Arr $p 'keeps') + @(Get-Arr $p 'loses'))) { if (-not $Features.ContainsKey([string]$fid)) { Add-Err $pw "unknown feature '$fid' in keeps/loses" } }
            foreach ($fid in @(Get-Arr $p 'keeps')) { if (@(Get-Arr $p 'loses') -contains $fid) { Add-Err $pw "feature '$fid' is in keeps AND loses" } }
            if ($type -eq 'base') {
                foreach ($ff in @(Get-Arr $p 'recommendedFor')) { if (@('desktop', 'laptop') -notcontains [string]$ff) { Add-Err $pw 'recommendedFor: desktop|laptop only' } }
                if (-not (Has-Prop $p 'extends')) { Add-Err $pw "missing 'extends' (null for the root base)" }
                if (@(Get-Arr $p 'ids').Count -eq 0) { Add-Err $pw 'a base needs ids' }
                if (Has-Prop $p 'removes') { Add-Err $pw "'removes' is only for add-ons" }
            } elseif ($type -eq 'addon') {
                if (Has-Prop $p 'extends') { Add-Err $pw "'extends' is only for bases" }
                if (Has-Prop $p 'recommendedFor') { Add-Err $pw "'recommendedFor' is only for bases" }
                if (@(Get-Arr $p 'ids').Count -eq 0 -and @(Get-Arr $p 'removes').Count -eq 0) { Add-Err $pw 'an add-on must add or remove something' }
            }
            # the tweaks themselves
            $seen = @{}
            $risk = 0
            $hasAction = $false; $hasToggle = $false
            foreach ($tid in @(Get-Arr $p 'ids')) {
                if ($seen.ContainsKey([string]$tid)) { Add-Err $pw "id '$tid' listed twice" }; $seen[[string]$tid] = 1
                if (-not $AllTweaks.ContainsKey([string]$tid)) { if (-not $File) { Add-Err $pw "unknown tweak id '$tid'" }; continue }
                $t = $AllTweaks[[string]$tid]
                $tk = 'toggle'; if (Has-Prop $t 'kind') { $tk = [string]$t.kind }
                if ($RiskRank[[string]$t.risk] -gt $risk) { $risk = $RiskRank[[string]$t.risk] }
                if ($RiskRank[[string]$t.risk] -gt $RiskRank[[string]$p.maxRisk]) { Add-Err $pw "'$tid' is $($t.risk), above maxRisk $($p.maxRisk)" }
                if ([string]$t.risk -eq 'risky') { Add-Err $pw "'$tid' is risky - never allowed in presets" }
                if (@($t.tags) -contains 'security-off') { Add-Err $pw "'$tid' switches protection off - never in presets" }
                if ($tk -eq 'remove') { Add-Err $pw "'$tid' is an Appx removal - not allowed in presets" }
                if ($tk -eq 'action') {
                    $hasAction = $true
                    if ($prid -ne 'clean') { Add-Err $pw "'$tid' is a one-shot action - only allowed in the 'clean' add-on" }
                    if ([string](Get-Prop $t 'tier') -eq 'optin') { Add-Err $pw "'$tid' is an opt-in clean item - never in presets" }
                } else { $hasToggle = $true }
            }
            if ($hasAction -and $hasToggle) { Add-Err $pw 'toggles and one-shot actions must not be mixed in one entry' }
            # VELOX 4.1: "optional" = the "Noch mehr, mit Risiko" row of a base (Maximum): trade-off tweaks the preview offers, off by default.
            # Never part of 'ids' (so never automatic), never for a base that is recommended for laptops, every id a real toggle with a risk.
            if (Has-Prop $p 'optional') {
                $ow = "$pw optional"
                $opt = Get-Prop $p 'optional'
                if ($type -ne 'base') { Add-Err $ow "'optional' is only for bases" }
                foreach ($f in @('id', 'name', 'tagline', 'desc', 'ids')) { if (-not (Has-Prop $opt $f)) { Add-Err $ow "missing '$f'" } }
                if ([string](Get-Prop $opt 'id') -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err $ow 'id must be lower-case words with -' }
                if (([string](Get-Prop $opt 'name')).Length -gt 40 -or [string]::IsNullOrWhiteSpace([string](Get-Prop $opt 'name'))) { Add-Err $ow 'name must be 1..40 chars' }
                if (([string](Get-Prop $opt 'tagline')).Length -gt 60 -or [string]::IsNullOrWhiteSpace([string](Get-Prop $opt 'tagline'))) { Add-Err $ow 'tagline must be 1..60 chars' }
                $od = [string](Get-Prop $opt 'desc')
                if ([string]::IsNullOrWhiteSpace($od) -or $od.Length -gt 400) { Add-Err $ow 'desc must be 1..400 chars' }
                if (@(Get-Arr $p 'recommendedFor') -contains 'laptop') { Add-Err $ow 'a base that is recommended for laptops must not offer risky extras' }
                $oids = @(Get-Arr $opt 'ids')
                if ($oids.Count -eq 0) { Add-Err $ow "'ids' must not be empty" }
                $oseen = @{}
                foreach ($oid in $oids) {
                    $oid = [string]$oid
                    if ($oseen.ContainsKey($oid)) { Add-Err $ow "id '$oid' listed twice" }; $oseen[$oid] = 1
                    if ($seen.ContainsKey($oid)) { Add-Err $ow "'$oid' is already part of the package - the extra row only holds what is NOT automatic"; continue }
                    if (-not $AllTweaks.ContainsKey($oid)) { if (-not $File) { Add-Err $ow "unknown tweak id '$oid'" }; continue }
                    $ot = $AllTweaks[$oid]
                    $otk = 'toggle'; if (Has-Prop $ot 'kind') { $otk = [string]$ot.kind }
                    if ($otk -ne 'toggle') { Add-Err $ow "'$oid' must be a toggle" }
                    if ([string]$ot.risk -eq 'safe') { Add-Err $ow "'$oid' is safe - it belongs into the package, not into the risk row" }
                    if ([string]$ot.risk -eq 'risky' -and [string]::IsNullOrWhiteSpace([string](Get-Prop $ot 'warning'))) { Add-Err $ow "'$oid' is risky without a warning" }
                }
                $ocf = Find-Conflict ([string[]](@(Get-Arr $p 'ids') + $oids))
                if ($ocf) { Add-Err $ow "conflicting tweaks between the package and its risk row: $ocf" }
            }
            if (-not $File -and $AllTweaks.Count -gt 0 -and @(Get-Arr $p 'ids').Count -gt 0 -and $RiskRank[[string]$p.maxRisk] -ne $risk) { Add-Err $pw ("maxRisk says {0}, but the riskiest tweak inside is {1} - the badge must tell the truth" -f $p.maxRisk, (@('safe', 'moderate', 'risky')[$risk])) }
            if (@(Get-Arr $p 'loses').Count -eq 0 -and @(Get-Arr $p 'ids').Count -gt 0 -and $risk -gt 0) { Add-Err $pw "contains moderate tweaks (trade-offs) but 'loses' is empty" }
            $i = 0
            foreach ($r in @(Get-Arr $p 'removes')) {
                $rw = "$pw removes[$i]"
                $rid = [string](Get-Prop $r 'id')
                if (-not $File -and -not $AllTweaks.ContainsKey($rid)) { Add-Err $rw "unknown tweak id '$rid'" }
                if ($seen.ContainsKey($rid)) { Add-Err $rw "'$rid' is added and removed by the same add-on" }
                $why = [string](Get-Prop $r 'why')
                if ([string]::IsNullOrWhiteSpace($why) -or $why.Length -gt 200) { Add-Err $rw "'why' must say in 1..200 chars why it does not fit" }
                $i++
            }
        }
        # composition helpers over the parsed entries
        $idsOf = { param($x) @(@(Get-Arr $PE[$x] 'ids') | ForEach-Object { [string]$_ }) }
        $compose = {
            param([string]$b, [string[]]$adds)
            $list = New-Object System.Collections.Generic.List[string]
            $have = @{}
            foreach ($x in @(@(& $idsOf $b) + @($adds | ForEach-Object { & $idsOf $_ }))) { if (-not $have.ContainsKey($x)) { $have[$x] = 1; $list.Add($x) } }
            $rm = @{}
            foreach ($a in $adds) { foreach ($r in @(Get-Arr $PE[$a] 'removes')) { $rm[[string]$r.id] = 1 } }
            return @($list | Where-Object { -not $rm.ContainsKey($_) })
        }
        $breaks = { param([string]$fid, [string[]]$set) @(@(Get-Arr $Features[$fid] 'breakers') | Where-Object { $set -contains [string]$_ }) }
        # bases: one root, strict supersets along "extends", the parent named in the text
        $roots = @($bases | Where-Object { $null -eq (Get-Prop $PE[$_] 'extends') })
        if ($bases.Count -gt 0 -and $roots.Count -ne 1) { Add-Err 'presets.json' ("exactly one root base (extends: null) required, found {0}" -f $roots.Count) }
        foreach ($b in $bases) {
            $pw = "presets.json :: $b"
            $par = Get-Prop $PE[$b] 'extends'
            if ($null -ne $par) {
                $par = [string]$par
                if (-not $PE.Contains($par) -or [string]$PE[$par].type -ne 'base') { Add-Err $pw "extends '$par' is not a base"; continue }
                $mine = @(& $idsOf $b); $theirs = @(& $idsOf $par)
                $missing = @($theirs | Where-Object { $mine -notcontains $_ })
                if ($missing.Count -gt 0) { Add-Err $pw ("claims to extend '{0}' but lacks {1}: {2}" -f $par, $missing.Count, (($missing | Select-Object -First 5) -join ', ')) }
                if ($mine.Count -le $theirs.Count) { Add-Err $pw "must add something to '$par' (strict superset)" }
                $pn = [string]$PE[$par].name
                if (([string]$PE[$b].desc) -notmatch [regex]::Escape('„' + $pn + '“')) { Add-Err $pw "desc must name its parent as „$pn“ (it is everything from it plus more)" }
                # no cycles
                $seenB = @{ $b = 1 }; $cur = $par
                while ($null -ne $cur -and $PE.Contains([string]$cur)) { if ($seenB.ContainsKey([string]$cur)) { Add-Err $pw 'extends forms a cycle'; break }; $seenB[[string]$cur] = 1; $cur = Get-Prop $PE[[string]$cur] 'extends' }
            }
        }
        foreach ($a in $addons) {
            $pw = "presets.json :: $a"
            if ($roots.Count -eq 1) {
                $dup = @(@(& $idsOf $a) | Where-Object { @(& $idsOf $roots[0]) -contains $_ })
                if ($dup.Count -gt 0) { Add-Err $pw ("adds what every base already has (root '{0}'): {1}" -f $roots[0], (($dup | Select-Object -First 5) -join ', ')) }
            }
            $everywhere = @($bases | ForEach-Object { & $idsOf $_ }) + @($addons | ForEach-Object { & $idsOf $_ })
            foreach ($r in @(Get-Arr $PE[$a] 'removes')) { if ($everywhere -notcontains [string]$r.id) { Add-Err $pw "removes '$($r.id)', which no base or add-on contains" } }
            $useful = $false
            foreach ($b in $bases) {
                $with = @(& $compose $b @($a)); $without = @(& $idsOf $b)
                if ($with.Count -ne $without.Count -or @($with | Where-Object { $without -notcontains $_ }).Count -gt 0) { $useful = $true }
            }
            if (-not $useful -and $bases.Count -gt 0) { Add-Err $pw 'changes nothing on any base' }
        }
        # every combination: no conflicts, laptop safety, keeps hold
        $combos = New-Object System.Collections.Generic.List[object]
        $n = $addons.Count
        if ($n -le 10) {
            for ($mask = 0; $mask -lt [math]::Pow(2, $n); $mask++) {
                $sel = @(); for ($k = 0; $k -lt $n; $k++) { if (($mask -band [int][math]::Pow(2, $k)) -ne 0) { $sel += $addons[$k] } }
                foreach ($b in $bases) { $combos.Add(@{ base = $b; addons = $sel }) }
            }
        }
        foreach ($c in $combos) {
            $set = @(& $compose $c.base $c.addons)
            $label = (@($c.base) + @($c.addons)) -join '+'
            $cf = Find-Conflict $set
            if ($cf) { Add-Err "presets.json :: $label" "conflicting tweaks in one preset: $cf" }
            if (@(Get-Arr $PE[$c.base] 'recommendedFor') -contains 'laptop') {
                foreach ($x in $set) {
                    if (-not $AllTweaks.ContainsKey($x)) { continue }
                    $tags = @($AllTweaks[$x].tags)
                    $ff = [string](Get-Prop (Get-Prop $AllTweaks[$x] 'when') 'formFactor')
                    if ($tags -contains 'laptop-bad') { Add-Err "presets.json :: $label" "'$x' is tagged laptop-bad, but '$($c.base)' is recommended for laptops" }
                    elseif ($tags -contains 'desktop' -and $ff -ne 'desktop') { Add-Err "presets.json :: $label" "'$x' is a desktop tweak without when.formFactor=desktop, but '$($c.base)' is recommended for laptops" }
                }
            }
            foreach ($e in @(@($c.base) + @($c.addons))) {
                foreach ($fid in @(Get-Arr $PE[$e] 'keeps')) {
                    if (-not $Features.ContainsKey([string]$fid)) { continue }
                    # a base's promise holds for the base alone; an add-on's promise holds in EVERY combination with it
                    if ($e -eq $c.base -and $c.addons.Count -gt 0) { continue }
                    $hit = @(& $breaks ([string]$fid) $set)
                    if ($hit.Count -gt 0) { Add-Err "presets.json :: $label" ("'{0}' promises to keep '{1}', but contains {2}" -f $e, $fid, ($hit -join ', ')) }
                }
            }
        }
        foreach ($e in @($PE.Keys)) {
            $pw = "presets.json :: $e"
            $own = @(& $idsOf $e)
            foreach ($fid in @($Features.Keys)) {
                $hit = @(& $breaks $fid $own)
                $loses = @(Get-Arr $PE[$e] 'loses') -contains $fid
                if ($hit.Count -gt 0 -and -not $loses) { Add-Err $pw ("contains {0} - list '{1}' in 'loses' so the UI says what falls away" -f ($hit -join ', '), $fid) }
                if ($loses -and $hit.Count -eq 0) { Add-Err $pw "says it loses '$fid', but contains none of its breakers" }
                $words = @(Get-Arr $Features[$fid] 'words')
                $named = @($words | Where-Object { ([string]$PE[$e].desc) -match ('(?<![\w-])' + [regex]::Escape([string]$_) + '(?![\w-])') })
                if ($named.Count -gt 0 -and @(@(Get-Arr $PE[$e] 'keeps') + @(Get-Arr $PE[$e] 'loses')) -notcontains $fid) { Add-Err $pw ("desc mentions '{0}' - make it a checked claim (keeps or loses '{1}')" -f $named[0], $fid) }
            }
            $hostile = @($own | Where-Object { $AllTweaks.ContainsKey($_) -and (Test-X3dHostile $AllTweaks[$_]) })
            $saysX3d = ([string]$PE[$e].desc) -match 'X3D'
            if ($hostile.Count -gt 0 -and -not $saysX3d) { Add-Err $pw ("contains {0} - the desc must say what happens on Ryzen X3D with two chiplets" -f ($hostile -join ', ')) }
            if ($saysX3d -and $hostile.Count -eq 0) { Add-Err $pw 'desc talks about X3D, but nothing inside is X3D-relevant' }
            if ([string]$PE[$e].type -eq 'base' -and @(Get-Arr $PE[$e] 'recommendedFor') -contains 'laptop') {
                foreach ($x in $own) { if ($AllTweaks.ContainsKey($x) -and @($AllTweaks[$x].tags) -contains 'laptop-bad') { Add-Err $pw "'$x' is tagged laptop-bad" } }
            }
        }
        # composition keys: goals (KI goal -> preset) and legacy ids (presets of VELOX 1.x)
        $keyOk = {
            param([string]$key)
            $tok = @($key -split '\+')
            if ($tok.Count -lt 1 -or -not $PE.Contains($tok[0]) -or [string]$PE[$tok[0]].type -ne 'base') { return $false }
            $rest = @($tok | Select-Object -Skip 1)
            if (@($rest | Select-Object -Unique).Count -ne $rest.Count) { return $false }
            foreach ($t in $rest) { if (-not $PE.Contains($t) -or [string]$PE[$t].type -ne 'addon') { return $false } }
            return $true
        }
        $goals = Get-Prop $pd 'goals'
        if ($null -ne $goals) {
            foreach ($g in @($goals.PSObject.Properties)) {
                if ($AdvisorGoals -notcontains $g.Name) { Add-Err 'presets.json :: goals' "unknown KI goal '$($g.Name)'" }
                if (-not (& $keyOk ([string]$g.Value))) { Add-Err 'presets.json :: goals' "goal '$($g.Name)': '$($g.Value)' is not base[+add-on...]" }
            }
            foreach ($g in $AdvisorGoals) { if (-not (Has-Prop $goals $g)) { Add-Err 'presets.json :: goals' "KI goal '$g' has no preset" } }
        }
        $legacy = Get-Prop $pd 'legacy'
        if ($null -ne $legacy) {
            foreach ($l in @($legacy.PSObject.Properties)) {
                if ($PE.Contains($l.Name) -and [string]$PE[$l.Name].type -eq 'base') { Add-Err 'presets.json :: legacy' "'$($l.Name)' is a base today - no mapping needed" }
                if (-not (& $keyOk ([string]$l.Value))) { Add-Err 'presets.json :: legacy' "'$($l.Name)': '$($l.Value)' is not base[+add-on...]" }
            }
        }
    }
} elseif (-not $AllowMissing) { Add-Err $presetFile 'missing' }

# ---------------------------------------------------------------- detweak
$detFile = Join-Path $DataDir 'detweak.json'
if (Test-Path $detFile) {
    $dd = Read-JsonFile $detFile
    $seenKeys = @{}
    $i = 0
    foreach ($r in @(Get-Prop $dd 'registry')) {
        $w = "detweak.json registry[$i] $($r.name)"
        Test-RegPath $w (Get-Prop $r 'path')
        if (-not (Has-Prop $r 'name')) { Add-Err $w "'name' missing" }
        if (-not (Has-Prop $r 'default')) { Add-Err $w "'default' missing (null = delete)" }
        $k = [string](Get-Prop $r 'kind')
        if ($null -ne (Get-Prop $r 'default') -and $RegKinds -notcontains $k) { Add-Err $w "kind required when default is not null" }
        if ($null -ne (Get-Prop $r 'default')) { Test-RegValue $w $k (Get-Prop $r 'default') 'default' }
        foreach ($f in @('label','group')) { if ([string]::IsNullOrWhiteSpace([string](Get-Prop $r $f))) { Add-Err $w "'$f' missing" } }
        $key = ([string]$r.path + '|' + [string]$r.name).ToLowerInvariant()
        if ($seenKeys.ContainsKey($key)) { Add-Err $w 'duplicate entry' } else { $seenKeys[$key] = 1 }
        if ($RegIndex.ContainsKey($key)) {
            $tw = $AllTweaks[$RegIndex[$key]]
            foreach ($a in @($tw.actions)) {
                if ($a.type -eq 'reg' -and (([string]$a.path + '|' + [string]$a.name).ToLowerInvariant()) -eq $key) {
                    if ((ConvertTo-Json -InputObject $a.default -Compress) -ne (ConvertTo-Json -InputObject (Get-Prop $r 'default') -Compress)) {
                        Add-Err $w "default disagrees with catalog tweak '$($tw.id)' ($(ConvertTo-Json -InputObject $a.default -Compress) vs $(ConvertTo-Json -InputObject (Get-Prop $r 'default') -Compress))"
                    }
                }
            }
        }
        $i++
    }
    $i = 0
    foreach ($r in @(Get-Prop $dd 'registryKeys')) {
        $w = "detweak.json registryKeys[$i]"
        Test-RegPath $w (Get-Prop $r 'path')
        foreach ($f in @('label','group')) { if ([string]::IsNullOrWhiteSpace([string](Get-Prop $r $f))) { Add-Err $w "'$f' missing" } }
        $i++
    }
    foreach ($b in @(Get-Prop $dd 'bcd')) {
        if (-not ((Get-Prop $b 'name') -is [string])) { Add-Err 'detweak.json bcd' "name must be a string" }
        foreach ($f in @('label','group')) { if ([string]::IsNullOrWhiteSpace([string](Get-Prop $b $f))) { Add-Err "detweak.json bcd $($b.name)" "'$f' missing" } }
        if (@('nx','hypervisorlaunchtype','bootmenupolicy','device','osdevice','path','systemroot','recoverysequence','locale','inherit','displaymessageoverride','resumeobject','bootstatuspolicy') -contains ([string]$b.name).ToLowerInvariant()) {
            Add-Err "detweak.json bcd $($b.name)" 'this BCD element must not be deleted by detweak'
        }
    }
    foreach ($s in @(Get-Prop $dd 'services')) {
        $w = "detweak.json services $($s.name)"
        if ($StartTypes -notcontains [string](Get-Prop $s 'default')) { Add-Err $w 'default start type invalid' }
        if ((Has-Prop $s 'defaultWin11') -and $StartTypes -notcontains [string](Get-Prop $s 'defaultWin11')) { Add-Err $w 'defaultWin11 invalid' }
        foreach ($f in @('label','group')) { if ([string]::IsNullOrWhiteSpace([string](Get-Prop $s $f))) { Add-Err $w "'$f' missing" } }
    }
    foreach ($t in @(Get-Prop $dd 'tasks')) {
        $w = "detweak.json tasks $($t.path)"
        if (-not ([string](Get-Prop $t 'path')).StartsWith('\')) { Add-Err $w "path must start with '\'" }
        if (-not ((Get-Prop $t 'default') -is [bool])) { Add-Err $w 'default must be boolean' }
    }
    $cids = @{}
    foreach ($c in @(Get-Prop $dd 'commands')) {
        $w = "detweak.json commands $($c.id)"
        foreach ($f in @('id','label','desc','script','needs')) { if ([string]::IsNullOrWhiteSpace([string](Get-Prop $c $f))) { Add-Err $w "'$f' missing" } }
        if (-not ((Get-Prop $c 'defaultOn') -is [bool])) { Add-Err $w 'defaultOn must be boolean' }
        if ($Needs -notcontains [string](Get-Prop $c 'needs')) { Add-Err $w 'needs invalid' }
        # optional: 'moderate' marks a command that changes system-wide behaviour (UI shows a badge)
        if ((Has-Prop $c 'risk') -and @('safe', 'moderate') -notcontains [string](Get-Prop $c 'risk')) { Add-Err $w "risk must be safe|moderate" }
        if ((Has-Prop $c 'risk') -and [string](Get-Prop $c 'risk') -eq 'moderate' -and (Get-Prop $c 'defaultOn') -eq $true) { Add-Warn $w 'moderate command is defaultOn' }
        if ($cids.ContainsKey([string]$c.id)) { Add-Err $w 'duplicate command id' } else { $cids[[string]$c.id] = 1 }
        $s = [string](Get-Prop $c 'script')
        if (-not (Test-IsAscii $s)) { Add-Err $w 'script must be ASCII' }
        $tokens = $null; $perr = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($s, [ref]$tokens, [ref]$perr)
        if ($perr -and $perr.Count -gt 0) { Add-Err $w "script does not parse: $($perr[0].Message)" }
    }
} elseif (-not $AllowMissing) { Add-Err $detFile 'missing' }

# ---------------------------------------------------------------- BIOS recommendations
# data/bios/recommendations.json (core/Bios.ps1, docs/ARCHITECTURE.md "BIOS-Optimierer"). The website's
# phone page copies the file, so the texts follow the same rules as the app's.
$biosFile = Join-Path (Join-Path $DataDir 'bios') 'recommendations.json'
$BiosVendors = @('asus', 'msi', 'gigabyte', 'asrock', 'generic')
$BiosNeeds = @('secureBoot', 'tpm', 'vbs', 'uefi')
$BiosCpuTags = @('ryzen', 'x3d', 'x3d-locked', 'x3d-tunable', 'x3d-dual', 'ryzen-tunable', 'am5', 'raptor-lake', 'intel-k')
$BiosGpuTags = @('rebar-capable')
# fact -> the values core/Bios.ps1 ConvertTo-VxBiosFacts can produce
$BiosFacts = @{
    'ram.profile' = @('on', 'off', 'unknown'); 'ram.dualChannel' = @('yes', 'no', 'unknown'); 'gpu.rebar' = @('on', 'off', 'unknown')
    'firmware.mode' = @('uefi', 'legacy', 'unknown'); 'firmware.csm' = @('on', 'off', 'unknown'); 'firmware.secureBoot' = @('on', 'off', 'unknown')
    'tpm.state' = @('on', 'off', 'old', 'unknown'); 'tpm.ftpmStutter' = @('low', 'high', 'unknown'); 'virtualization.advice' = @('needed', 'nocost', 'optional', 'unknown')
    'bitlocker.state' = @('on', 'off', 'suspended', 'unknown')
}
# warning ids core/Bios.ps1 Get-VxBiosReport has a rule for
$BiosWarningIds = @('legacy-boot', 'intel-microcode', 'bios-old', 'bitlocker', 'vbs-fps', 'laptop', 'vendor-unknown', 'not-admin')

function Test-BiosText([string]$where, $value, [int]$max, [switch]$Optional) {
    if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) { if (-not $Optional) { Add-Err $where 'text missing' }; return }
    if (-not ($value -is [string])) { Add-Err $where 'must be a string'; return }
    if ($value.Length -gt $max) { Add-Err $where "longer than $max characters ($($value.Length))" }
    if ($value -match '[<>]') { Add-Err $where 'no HTML / angle brackets in texts' }
    if ($value.Contains('"')) { Add-Err $where 'use German quotes „…“, not "' }
    if ($value -match '\s$|^\s') { Add-Err $where 'leading/trailing whitespace' }
}

function Test-BiosSteps([string]$where, $steps, [switch]$NeedAny) {
    if ($steps -is [System.Array]) {
        if ($steps.Count -lt 1 -or $steps.Count -gt 6) { Add-Err $where 'needs 1-6 steps' }
        $i = 0
        foreach ($x in $steps) { Test-BiosText "$where[$i]" $x 220; $i++ }
        return
    }
    if ($null -eq $steps -or -not ($steps -is [System.Management.Automation.PSCustomObject])) { Add-Err $where 'steps must be an array or { any, amd, intel }'; return }
    $keys = @($steps.PSObject.Properties.Name)
    foreach ($k in $keys) {
        if (@('any', 'amd', 'intel') -notcontains $k) { Add-Err $where "unknown platform '$k' (any|amd|intel)"; continue }
        $list = @(Get-Prop $steps $k)
        if ($list.Count -lt 1 -or $list.Count -gt 6) { Add-Err "$where.$k" 'needs 1-6 steps' }
        $i = 0
        foreach ($x in $list) { Test-BiosText "$where.$k[$i]" $x 220; $i++ }
    }
    if (-not (($keys -contains 'amd') -and ($keys -contains 'intel')) -and -not ($keys -contains 'any')) { Add-Err $where "a platform list needs both 'amd' and 'intel', or 'any'" }
    if ($NeedAny -and $keys -notcontains 'any') { Add-Err $where "the generic steps need an 'any' list for other CPUs" }
}

if (-not $File -and (Test-Path -LiteralPath $biosFile)) {
    $bd = Read-JsonFile $biosFile
    if ($null -ne $bd) {
        $bw = 'bios/recommendations.json'
        if ((Get-Prop $bd 'version') -ne 1) { Add-Err $bw 'version must be 1 (the link format version, docs/ARCHITECTURE.md)' }
        $sl = Get-Prop $bd 'statusLabels'
        foreach ($k in @('o', 't', 'u')) { Test-BiosText "$bw statusLabels.$k" (Get-Prop $sl $k) 40 }
        $rl = Get-Prop $bd 'riskLabels'
        foreach ($k in @('safe', 'moderate')) { Test-BiosText "$bw riskLabels.$k" (Get-Prop $rl $k) 20 }
        if (Has-Prop $rl 'risky') { Add-Err $bw 'no risky BIOS recommendations (riskLabels.risky)' }
        $gen = Get-Prop $bd 'general'
        foreach ($k in @('pathNote', 'intro', 'saveNote')) { Test-BiosText "$bw general.$k" (Get-Prop $gen $k) 300 }
        foreach ($k in @('easyIntro', 'unknownPath')) { Test-BiosText "$bw general.$k" (Get-Prop $gen $k) 300 }
        $gst = Get-Prop $gen 'stability'
        if ($null -eq $gst) { Add-Err $bw 'general.stability missing (the "so testest du" guidance)' }
        else {
            Test-BiosText "$bw general.stability.title" (Get-Prop $gst 'title') 60
            Test-BiosText "$bw general.stability.intro" (Get-Prop $gst 'intro') 300
            $gsteps = @(Get-Prop $gst 'steps')
            if ($gsteps.Count -lt 2 -or $gsteps.Count -gt 6) { Add-Err $bw 'general.stability.steps needs 2-6 steps' }
            $gi = 0; foreach ($x in $gsteps) { Test-BiosText "$bw general.stability.steps[$gi]" $x 260; $gi++ }
        }
        if ([string](Get-Prop $gen 'recoveryUrl') -ne 'https://aka.ms/myrecoverykey') { Add-Err $bw 'general.recoveryUrl must be https://aka.ms/myrecoverykey' }
        $ven = Get-Prop $bd 'vendors'
        foreach ($v in $BiosVendors) {
            $vo = Get-Prop $ven $v
            if ($null -eq $vo) { Add-Err $bw "vendors.$v missing"; continue }
            foreach ($k in @('name', 'biosKey', 'advanced', 'save', 'help')) { Test-BiosText "$bw vendors.$v.$k" (Get-Prop $vo $k) 160 }
        }
        if ($null -ne $ven) { foreach ($k in @($ven.PSObject.Properties.Name)) { if ($BiosVendors -notcontains $k) { Add-Err $bw "unknown vendor '$k'" } } }
        $codes = @{}
        foreach ($g in @(Get-Prop $bd 'games')) {
            $gw = "$bw games $($g.code)"
            if ([string](Get-Prop $g 'code') -notmatch '^[a-z0-9]{3}$') { Add-Err $gw 'code must be 3 characters a-z0-9' }
            elseif ($codes.ContainsKey('g:' + $g.code)) { Add-Err $gw 'duplicate game code' } else { $codes['g:' + $g.code] = 1 }
            Test-BiosText "$gw name" (Get-Prop $g 'name') 40
            $needs = @(Get-Prop $g 'needs')
            if ($needs.Count -eq 0) { Add-Err $gw 'needs must name at least one feature' }
            foreach ($n in $needs) { if ($BiosNeeds -notcontains [string]$n) { Add-Err $gw "unknown need '$n'" } }
            $match = @(Get-Prop $g 'match') + @(Get-Prop $g 'services')
            if (@($match | Where-Object { $_ }).Count -eq 0) { Add-Err $gw 'match or services needed' }
            foreach ($m in @(Get-Prop $g 'match')) { if ([string]$m -ne ([string]$m).ToLowerInvariant() -or [string]::IsNullOrWhiteSpace([string]$m)) { Add-Err $gw "match '$m' must be lower case and non-empty" } }
        }
        $ids = @{}
        $items = @(Get-Prop $bd 'items')
        if ($items.Count -eq 0) { Add-Err $bw 'items must be a non-empty array' }
        foreach ($it in $items) {
            $iw = "$bw items $($it.id)"
            if ([string](Get-Prop $it 'id') -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') { Add-Err $iw 'id must be lower-case words with -' }
            elseif ($ids.ContainsKey([string]$it.id)) { Add-Err $iw 'duplicate id' } else { $ids[[string]$it.id] = 1 }
            if ([string](Get-Prop $it 'code') -notmatch '^[a-z]{2}$') { Add-Err $iw 'code must be two letters a-z (link format)' }
            elseif ($codes.ContainsKey('i:' + $it.code)) { Add-Err $iw "duplicate code '$($it.code)'" } else { $codes['i:' + $it.code] = 1 }
            if (@('core', 'optional') -notcontains [string](Get-Prop $it 'section')) { Add-Err $iw 'section must be core|optional' }
            if (@('safe', 'moderate') -notcontains [string](Get-Prop $it 'risk')) { Add-Err $iw 'risk must be safe|moderate (never risky)' }
            if (-not (Test-IsInt (Get-Prop $it 'impact')) -or [int](Get-Prop $it 'impact') -lt 1 -or [int](Get-Prop $it 'impact') -gt 3) { Add-Err $iw 'impact must be 1..3' }
            Test-BiosText "$iw title" (Get-Prop $it 'title') 70
            Test-BiosText "$iw why" (Get-Prop $it 'why') 400
            Test-BiosText "$iw info" (Get-Prop $it 'info') 500 -Optional
            $when = Get-Prop $it 'when'
            if ($null -ne $when) {
                foreach ($k in @($when.PSObject.Properties.Name)) {
                    $val = Get-Prop $when $k
                    switch ($k) {
                        'formFactor' { if (@('desktop', 'laptop') -notcontains [string]$val) { Add-Err $iw 'when.formFactor must be desktop|laptop' } }
                        'cpuVendor' { if (@('amd', 'intel') -notcontains [string]$val) { Add-Err $iw 'when.cpuVendor must be amd|intel' } }
                        'cpuTags' { foreach ($x in @($val)) { if ($BiosCpuTags -notcontains [string]$x) { Add-Err $iw "unknown cpu tag '$x'" } } }
                        'gpuTags' { foreach ($x in @($val)) { if ($BiosGpuTags -notcontains [string]$x) { Add-Err $iw "unknown gpu tag '$x'" } } }
                        'ramType' { foreach ($x in @($val)) { if (@('DDR3', 'DDR4', 'DDR5') -notcontains [string]$x) { Add-Err $iw "unknown RAM type '$x'" } } }
                        default { Add-Err $iw "unknown when condition '$k'" }
                    }
                }
            }
            $chk = Get-Prop $it 'check'
            if ($null -ne $chk) {
                $fact = [string](Get-Prop $chk 'fact')
                if (-not $BiosFacts.ContainsKey($fact)) { Add-Err $iw "check.fact '$fact' is not a known fact" }
                else {
                    foreach ($k in @('ok', 'todo')) { foreach ($x in @(Get-Prop $chk $k)) { if ($BiosFacts[$fact] -notcontains [string]$x) { Add-Err $iw "check.$k value '$x' is not a value of $fact" } } }
                    if (@(Get-Prop $chk 'ok').Count -eq 0) { Add-Err $iw 'check.ok must name at least one value' }
                }
            }
            # VELOX 3: the Einfach BIOS-Check (easy.rank orders it, at most 7 are shown), the "für Erfahrene" flag, the stability guidance
            $easy = Get-Prop $it 'easy'
            if ($null -ne $easy) {
                if (-not (Test-IsInt (Get-Prop $easy 'rank')) -or [int](Get-Prop $easy 'rank') -lt 1 -or [int](Get-Prop $easy 'rank') -gt 12) { Add-Err $iw 'easy.rank must be 1..12' }
                foreach ($k in @($easy.PSObject.Properties.Name)) { if (@('rank', 'hideWhenUnknown') -notcontains $k) { Add-Err $iw "easy.${k}: only rank|hideWhenUnknown" } }
            }
            if ((Has-Prop $it 'advanced') -and -not ((Get-Prop $it 'advanced') -is [bool])) { Add-Err $iw 'advanced must be true|false' }
            if ((Has-Prop $it 'stability')) {
                $stl = @(Get-Prop $it 'stability')
                if ($stl.Count -lt 1 -or $stl.Count -gt 4) { Add-Err $iw 'stability needs 1-4 lines' }
                $si = 0; foreach ($x in $stl) { Test-BiosText "$iw stability[$si]" $x 220; $si++ }
                if ([string](Get-Prop $it 'risk') -eq 'safe' -and -not (Get-Prop $it 'advanced')) { Add-Err $iw 'stability guidance belongs to moderate or advanced items' }
            }
            if ($null -ne $easy -and [string](Get-Prop $it 'risk') -eq 'moderate' -and [string](Get-Prop $it 'id') -ne 'virtualization') { Add-Err $iw 'a moderate item is not part of the Einfach check' }
            $feat = Get-Prop $it 'feature'
            if ($null -ne $feat -and $BiosNeeds -notcontains [string]$feat) { Add-Err $iw "unknown feature '$feat'" }
            if ((Has-Prop $it 'direction') -and @('on', 'off') -notcontains [string](Get-Prop $it 'direction')) { Add-Err $iw 'direction must be on|off' }
            $steps = Get-Prop $it 'steps'
            if ($null -eq $steps -or -not (Has-Prop $steps 'generic')) { Add-Err $iw 'steps.generic missing (fallback for every vendor)' }
            else {
                foreach ($k in @($steps.PSObject.Properties.Name)) {
                    if ($BiosVendors -notcontains $k) { Add-Err $iw "steps for unknown vendor '$k'"; continue }
                    $gs = Get-Prop $steps $k
                    if ($k -eq 'generic') { Test-BiosSteps "$iw steps.generic" $gs -NeedAny:(-not ($gs -is [System.Array])) } else { Test-BiosSteps "$iw steps.$k" $gs }
                }
            }
            foreach ($v in @(Get-Prop $it 'verified')) {
                if ($BiosVendors -notcontains [string]$v -or [string]$v -eq 'generic') { Add-Err $iw "verified: unknown vendor '$v'" }
                elseif (-not (Has-Prop $steps ([string]$v))) { Add-Err $iw "verified vendor '$v' has no own steps" }
            }
            if (-not (Has-Prop $it 'verified')) { Add-Err $iw "'verified' missing (list the vendors whose menu path was checked, [] if none)" }
            $st = Get-Prop $it 'statusText'
            if ($null -ne $st) { foreach ($k in @($st.PSObject.Properties.Name)) { if (@('o', 't', 'u') -notcontains $k) { Add-Err $iw "statusText.${k}: only o|t|u" } else { Test-BiosText "$iw statusText.$k" (Get-Prop $st $k) 40 } } }
        }
        foreach ($w in @(Get-Prop $bd 'warnings')) {
            $ww = "$bw warnings $($w.id)"
            if ($BiosWarningIds -notcontains [string](Get-Prop $w 'id')) { Add-Err $ww 'unknown warning id (core/Bios.ps1 Get-VxBiosReport has no rule for it)' }
            elseif ($codes.ContainsKey('w:' + $w.id)) { Add-Err $ww 'duplicate warning id' } else { $codes['w:' + $w.id] = 1 }
            if ([string](Get-Prop $w 'code') -notmatch '^[a-z]{2}$') { Add-Err $ww 'code must be two letters a-z' }
            elseif ($codes.ContainsKey('wc:' + $w.code)) { Add-Err $ww "duplicate warning code '$($w.code)'" } else { $codes['wc:' + $w.code] = 1 }
            if (@('bad', 'warn', 'info') -notcontains [string](Get-Prop $w 'severity')) { Add-Err $ww 'severity must be bad|warn|info' }
            Test-BiosText "$ww title" (Get-Prop $w 'title') 70
            Test-BiosText "$ww text" (Get-Prop $w 'text') 600
            $tw = Get-Prop $w 'tweak'
            if ($null -ne $tw -and $AllTweaks.Count -gt 0 -and -not $AllTweaks.ContainsKey([string]$tw)) { Add-Err $ww "tweak '$tw' is not in the catalog" }
        }
        foreach ($id in $BiosWarningIds) { if (-not $codes.ContainsKey('w:' + $id)) { Add-Err $bw "warning '$id' missing (core/Bios.ps1 shows it)" } }
    }
} elseif (-not $File -and -not $AllowMissing -and ((Resolve-Path -LiteralPath $DataDir).Path -eq (Resolve-Path -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'data')).Path)) {
    # the app's own data folder must have it; a test catalog (tests/fixtures/data) borrows the app's file
    Add-Err $biosFile 'missing'
}

# ---------------------------------------------------------------- report
$total = $AllTweaks.Count
if (-not $Quiet) {
    foreach ($w in $script:Warnings) { Write-Host $w -ForegroundColor Yellow }
}
foreach ($e in $script:Errors) { Write-Host $e -ForegroundColor Red }
$risky = @($AllTweaks.Values | Where-Object { $_.risk -eq 'risky' }).Count
$biosNote = ''
if (Get-Variable -Name bd -ErrorAction SilentlyContinue) { if ($null -ne $bd) { $biosNote = (', {0} BIOS items' -f @(Get-Prop $bd 'items').Count) } }
Write-Host ("Catalog: {0} tweaks in {1} files, {2} risky{5} - {3} error(s), {4} warning(s)" -f $total, (@($others + $files)).Count, $risky, $script:Errors.Count, $script:Warnings.Count, $biosNote)
if ($script:Errors.Count -gt 0) { exit 1 }
exit 0
