# Shared helpers for the permanent browser server (Acelvihar).
# ASCII-only on purpose: Windows PowerShell 5.1 reads BOM-less scripts as ANSI.

function Get-AlwaysOnPaths {
    $alwaysOnDir = $PSScriptRoot
    $toolsDir = Split-Path -Parent $alwaysOnDir
    $gameDir = Split-Path -Parent $toolsDir
    $repoDir = Split-Path -Parent $gameDir
    $localDir = Join-Path $env:LOCALAPPDATA 'Acelvihar'
    return @{
        AlwaysOnDir = $alwaysOnDir
        ToolsDir = $toolsDir
        GameDir = $gameDir
        RepoDir = $repoDir
        WebBuildDir = Join-Path $repoDir 'web_build'
        ConfigDir = $localDir
        ConfigPath = Join-Path $localDir 'server.json'
        DataDir = Join-Path $localDir 'data'
        LogDir = Join-Path $localDir 'logs'
        GuardPid = Join-Path $localDir 'guard.pid'
        GodotPid = Join-Path $localDir 'godot.pid'
        NgrokPid = Join-Path $localDir 'ngrok.pid'
        TunnelPid = Join-Path $localDir 'tunnel.pid'
        PublicUrlFile = Join-Path (Join-Path $localDir 'data') 'public_url.txt'
        CloudflaredLocal = Join-Path $toolsDir 'cloudflared\cloudflared.exe'
        GuardScript = Join-Path $alwaysOnDir 'always_on_guard.ps1'
        StartVbs = Join-Path $alwaysOnDir 'always_on_start.vbs'
        OpenClientVbs = Join-Path $alwaysOnDir 'open_client.vbs'
        OpenClientScript = Join-Path $alwaysOnDir 'open_client.ps1'
        CtlScript = Join-Path $alwaysOnDir 'always_on_ctl.ps1'
        BuildWebScript = Join-Path $gameDir 'tools\build_web.ps1'
        GodotExe = Join-Path $env:USERPROFILE 'Godot\Godot_v4.7.2-stable_win64_console.exe'
        BuildLog = Join-Path (Join-Path $localDir 'logs') 'build_web.log'
    }
}

function Ensure-AlwaysOnDirs {
    param($Paths)
    foreach ($dir in @($Paths.ConfigDir, $Paths.LogDir)) {
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
    }
}

function Get-ConfigValue {
    param($Config, [string]$Name, $Default = $null)
    if ($null -eq $Config) { return $Default }
    $prop = $Config.PSObject.Properties[$Name]
    if ($null -eq $prop) { return $Default }
    return $prop.Value
}

function Read-AlwaysOnConfig {
    param($Paths)
    if (-not (Test-Path -LiteralPath $Paths.ConfigPath)) { return $null }
    try {
        $text = Get-Content -LiteralPath $Paths.ConfigPath -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($text)) { return $null }
        return ($text | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        return $null
    }
}

function Save-AlwaysOnConfig {
    param($Paths, $Config)
    Ensure-AlwaysOnDirs $Paths
    $Config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Paths.ConfigPath -Encoding UTF8
}

function New-OwnerToken {
    return [guid]::NewGuid().ToString('N')
}

function Write-AlwaysOnLog {
    param($Paths, [string]$Name, [string]$Message)
    Ensure-AlwaysOnDirs $Paths
    $logPath = Join-Path $Paths.LogDir ($Name + '.log')
    try {
        if ((Test-Path -LiteralPath $logPath) -and ((Get-Item -LiteralPath $logPath).Length -gt 5MB)) {
            Move-Item -LiteralPath $logPath -Destination ($logPath + '.prev') -Force -ErrorAction SilentlyContinue
        }
        $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
    } catch {
    }
}

function Test-LocalWeb {
    param([int]$Port, [int]$TimeoutSec = 2)
    try {
        $resp = Invoke-WebRequest -UseBasicParsing -Method Head -Uri ("http://127.0.0.1:{0}/" -f $Port) -TimeoutSec $TimeoutSec -ErrorAction Stop
        return ($resp.StatusCode -eq 200)
    } catch {
        return $false
    }
}

function Test-PortListening {
    param([int]$Port)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        $waited = $async.AsyncWaitHandle.WaitOne(400)
        if (-not $waited) { return $false }
        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Get-NgrokPublicUrl {
    param([int]$Port)
    try {
        $api = Invoke-RestMethod -Uri 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 2 -ErrorAction Stop
    } catch {
        return $null
    }
    foreach ($tunnel in @($api.tunnels)) {
        $addr = ''
        try { $addr = [string]$tunnel.config.addr } catch { }
        $matchesPort = $addr.EndsWith((":{0}" -f $Port)) -or $addr -eq ("http://localhost:{0}" -f $Port) -or $addr -eq ("http://127.0.0.1:{0}" -f $Port)
        if ($matchesPort) {
            $url = [string]$tunnel.public_url
            if ($url -match '^https?://') {
                return ($url.TrimEnd('/') + '/')
            }
        }
    }
    return $null
}

# Cloudflare quick tunnel (free, no account, no traffic quota): cloudflared tunnel --url http://localhost:<port>
# gives a random https://<words>.trycloudflare.com address; it changes whenever cloudflared restarts.
function Find-Cloudflared {
    param($Paths, [string]$Configured = '')
    $candidates = @($Configured, $Paths.CloudflaredLocal,
        (Join-Path ${env:ProgramFiles(x86)} 'cloudflared\cloudflared.exe'),
        (Join-Path $env:ProgramFiles 'cloudflared\cloudflared.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\cloudflared.exe'))
    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath $c)) { return $c }
    }
    $cmd = Get-Command cloudflared -ErrorAction SilentlyContinue
    if ($null -ne $cmd) { return $cmd.Source }
    return ''
}

function Get-CloudflarePublicUrl {
    param([int]$MetricsPort)
    # cloudflared hands out the address before it reaches Cloudflare's edge; /ready answers 200 only once the
    # tunnel is connected, so a blocked network (port 7844) never publishes a dead link.
    try {
        $ready = Invoke-WebRequest -UseBasicParsing -Uri ('http://127.0.0.1:{0}/ready' -f $MetricsPort) -TimeoutSec 2 -ErrorAction Stop
        if ($ready.StatusCode -ne 200) { return $null }
    } catch {
        return $null
    }
    try {
        $r = Invoke-RestMethod -Uri ('http://127.0.0.1:{0}/quicktunnel' -f $MetricsPort) -TimeoutSec 2 -ErrorAction Stop
        $h = [string]$r.hostname
        if ($h -match '\.trycloudflare\.com$') { return ('https://' + $h + '/') }
    } catch {
    }
    return $null
}

# localhost.run (free, no account, nothing to install): Windows' built-in OpenSSH client opens
# ssh -R 80:127.0.0.1:<port> nokey@localhost.run over port 22 and gets a random https://<id>.lhr.life address.
function Find-Ssh {
    $p = Join-Path $env:SystemRoot 'System32\OpenSSH\ssh.exe'
    if (Test-Path -LiteralPath $p) { return $p }
    $cmd = Get-Command ssh -ErrorAction SilentlyContinue
    if ($null -ne $cmd) { return $cmd.Source }
    return ''
}

function Get-LocalhostRunPublicUrl {
    param($Paths)
    $log = Join-Path $Paths.LogDir 'localhostrun.log'
    try {
        $m = Select-String -LiteralPath $log -Pattern 'https://[a-z0-9.-]+\.lhr\.life' -AllMatches -ErrorAction Stop | Select-Object -Last 1
        if ($m) { return ($m.Matches[-1].Value + '/') }
    } catch {
    }
    return $null
}

function Get-TunnelKind {
    param($Config)
    $kind = [string](Get-ConfigValue $Config 'tunnel' 'cloudflare')
    if (@('localhostrun', 'cloudflare', 'ngrok', 'none') -notcontains $kind) { $kind = 'cloudflare' }
    return $kind
}

# Public address of the configured tunnel ('cloudflare' default, 'localhostrun', 'ngrok' or 'none').
function Get-TunnelPublicUrl {
    param($Config, [int]$HttpPort)
    $kind = Get-TunnelKind $Config
    if ($kind -eq 'ngrok') { return (Get-NgrokPublicUrl $HttpPort) }
    if ($kind -eq 'none') { return $null }
    if ($kind -eq 'localhostrun') { return (Get-LocalhostRunPublicUrl (Get-AlwaysOnPaths)) }
    return (Get-CloudflarePublicUrl ([int](Get-ConfigValue $Config 'cloudflared_metrics_port' 20241)))
}

function Stop-TrackedProcess {
    param([string]$PidFile)
    if (-not (Test-Path -LiteralPath $PidFile)) { return $false }
    $raw = ''
    try {
        $raw = (Get-Content -LiteralPath $PidFile -Raw -ErrorAction Stop).Trim()
    } catch {
    }
    if ($raw -notmatch '^\d+$') {
        Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
        return $false
    }
    $procId = [int]$raw
    $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
    if ($null -eq $proc) { return $false }
    try {
        Stop-Process -Id $procId -Force -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}
