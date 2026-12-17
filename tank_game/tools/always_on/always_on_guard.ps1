# Keeps the browser server (room hub) and the public tunnel (Cloudflare quick tunnel by default) alive.
# It is started hidden at user logon by always_on_start.vbs.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'always_on_common.ps1')
$ao = Get-AlwaysOnPaths
Ensure-AlwaysOnDirs $ao

function Write-GuardLog {
    param([string]$Message)
    Write-AlwaysOnLog $ao 'guard' $Message
}

function Test-ProcessAlive {
    param($Process)
    if ($null -eq $Process) { return $false }
    try { return (-not $Process.HasExited) } catch { return $false }
}

$createdNew = $false
$mutex = [System.Threading.Mutex]::new($true, 'Local\AcelviharWebServerGuard', [ref]$createdNew)
if (-not $createdNew) {
    Write-GuardLog 'Another guard instance is already running.'
    exit 0
}

$cfg = Read-AlwaysOnConfig $ao
if ($null -eq $cfg) {
    Write-GuardLog 'server.json is missing; run always_on_ctl.ps1 install first.'
    exit 1
}

$ownerToken = [string](Get-ConfigValue $cfg 'owner_token' '')
if ([string]::IsNullOrWhiteSpace($ownerToken)) {
    Write-GuardLog 'owner_token is missing from server.json.'
    exit 1
}
$httpPort = [int](Get-ConfigValue $cfg 'http_port' 8060)
# The server runs as a room hub: profiles + room list on http_port; every room is its own local game server
# on room_port_base.. (the hub forwards /ws/<room> to it, so the single ngrok tunnel is enough).
$roomPortBase = [int](Get-ConfigValue $cfg 'room_port_base' 9100)
if ($httpPort -le 0 -or $httpPort -gt 65535 -or $roomPortBase -le 0 -or $roomPortBase -gt 65000) {
    Write-GuardLog 'Invalid ports in server.json.'
    exit 1
}
$dataDir = [string](Get-ConfigValue $cfg 'data_dir' $ao.DataDir)
if ([string]::IsNullOrWhiteSpace($dataDir)) { $dataDir = $ao.DataDir }
$godotExe = [string](Get-ConfigValue $cfg 'godot_exe' $ao.GodotExe)
if ([string]::IsNullOrWhiteSpace($godotExe)) { $godotExe = $ao.GodotExe }

# Public tunnel (server.json "tunnel"):
#   'cloudflare' (default)   - free quick tunnel via cloudflared, no traffic quota (needs outbound port 7844)
#   'localhostrun'           - free, no account, Windows' own ssh client (port 22); the free tier throttles
#   'ngrok'                  - static dev domain, 1 GB/month on the free plan
#   'none'                   - local only
# The localhost.run and Cloudflare addresses are random and change when the tunnel restarts.
$tunnelKind = Get-TunnelKind $cfg
$metricsPort = [int](Get-ConfigValue $cfg 'cloudflared_metrics_port' 20241)
$tunnelExe = ''
if ($tunnelKind -eq 'ngrok') {
    $tunnelExe = [string](Get-ConfigValue $cfg 'ngrok_exe' '')
    if ([string]::IsNullOrWhiteSpace($tunnelExe)) {
        $ngrokCommand = Get-Command ngrok -ErrorAction SilentlyContinue
        if ($null -ne $ngrokCommand) { $tunnelExe = $ngrokCommand.Source }
    }
} elseif ($tunnelKind -eq 'cloudflare') {
    $tunnelExe = Find-Cloudflared $ao ([string](Get-ConfigValue $cfg 'cloudflared_exe' ''))
} elseif ($tunnelKind -eq 'localhostrun') {
    $tunnelExe = Find-Ssh
}
$tunnelLog = Join-Path $ao.LogDir ($tunnelKind + '.log')
$tunnelErr = Join-Path $ao.LogDir ($tunnelKind + '.err.log')

# A quick tunnel address from an earlier run is dead; ngrok keeps its static domain.
$publicUrl = ''
if ($tunnelKind -eq 'ngrok') { $publicUrl = [string](Get-ConfigValue $cfg 'public_url' '') }

# The hub reads the current public address from this file, so a new tunnel address needs no server restart.
function Write-PublicUrlFile {
    param([string]$Url)
    try {
        $dir = Split-Path -Parent $ao.PublicUrlFile
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Set-Content -LiteralPath $ao.PublicUrlFile -Value $Url -Encoding ASCII
    } catch {
    }
}
Write-PublicUrlFile $publicUrl

function Get-LiveTunnelUrl {
    if ($tunnelKind -eq 'ngrok') { return (Get-NgrokPublicUrl $httpPort) }
    if ($tunnelKind -eq 'none' -or -not (Test-ProcessAlive $script:tunnelProcess)) { return $null }
    if ($tunnelKind -eq 'localhostrun') { return (Get-LocalhostRunPublicUrl $ao) }
    $u = Get-CloudflarePublicUrl $metricsPort
    if ($u) { return $u }
    # fallback: cloudflared prints the address in its log
    try {
        $m = Select-String -LiteralPath $tunnelErr -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' -AllMatches -ErrorAction Stop | Select-Object -Last 1
        if ($m) { return ($m.Matches[-1].Value + '/') }
    } catch {
    }
    return $null
}

Set-Content -LiteralPath $ao.GuardPid -Value $PID -Encoding ASCII
Write-GuardLog ('Guard started, pid={0}, http={1}, rooms from port {2}, tunnel={3}' -f $PID, $httpPort, $roomPortBase, $tunnelKind)

$script:tunnelProcess = $null
$godotProcess = $null
$tunnelFailures = 0
$godotFailures = 0
$tunnelNextStart = Get-Date
$godotNextStart = Get-Date
$godotStartedAt = Get-Date
$healthFailures = 0
$portWarnAt = [datetime]::MinValue
$missingBuildAt = [datetime]::MinValue

while ($true) {
    try {
        $now = Get-Date
        $liveUrl = Get-LiveTunnelUrl
        if ($liveUrl -and ($liveUrl -ne $publicUrl)) {
            $publicUrl = $liveUrl
            $cfg | Add-Member -NotePropertyName public_url -NotePropertyValue $publicUrl -Force
            Save-AlwaysOnConfig $ao $cfg
            Write-PublicUrlFile $publicUrl
            Write-GuardLog ('Public URL updated: {0}' -f $publicUrl)
        }

        if ($tunnelKind -ne 'none') {
            if (-not (Test-ProcessAlive $script:tunnelProcess)) {
                if ($null -ne $script:tunnelProcess) {
                    $delay = [int][math]::Min(60, 5 * [math]::Pow(2, $tunnelFailures))
                    Write-GuardLog ('{0} exited; restart in {1}s.' -f $tunnelKind, $delay)
                    $tunnelNextStart = $now.AddSeconds($delay)
                    $tunnelFailures = [math]::Min(5, $tunnelFailures + 1)
                }
                $script:tunnelProcess = $null
            }
            # ngrok: an agent started elsewhere for our port is used as it is
            $needOwn = -not (Test-ProcessAlive $script:tunnelProcess) -and -not ($tunnelKind -eq 'ngrok' -and $liveUrl)
            if ($needOwn -and $now -ge $tunnelNextStart) {
                if ([string]::IsNullOrWhiteSpace($tunnelExe) -or -not (Test-Path -LiteralPath $tunnelExe)) {
                    Write-GuardLog ('{0} executable not found ({1}); the local client still works.' -f $tunnelKind, $tunnelExe)
                    $tunnelNextStart = $now.AddSeconds(60)
                } else {
                    try {
                        if ($tunnelKind -eq 'ngrok') {
                            $targs = 'http {0} --log stdout' -f $httpPort
                        } elseif ($tunnelKind -eq 'localhostrun') {
                            $targs = '-T -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -R 80:127.0.0.1:{0} nokey@localhost.run' -f $httpPort
                        } else {
                            $targs = 'tunnel --no-autoupdate --metrics 127.0.0.1:{0} --url http://127.0.0.1:{1}' -f $metricsPort, $httpPort
                        }
                        $script:tunnelProcess = Start-Process -FilePath $tunnelExe -ArgumentList $targs -WindowStyle Hidden -RedirectStandardOutput $tunnelLog -RedirectStandardError $tunnelErr -PassThru
                        Set-Content -LiteralPath $ao.TunnelPid -Value $script:tunnelProcess.Id -Encoding ASCII
                        Write-GuardLog ('{0} started, pid={1}.' -f $tunnelKind, $script:tunnelProcess.Id)
                        $tunnelNextStart = $now.AddSeconds(5)
                    } catch {
                        Write-GuardLog ('Could not start {0}: {1}' -f $tunnelKind, $_.Exception.Message)
                        $script:tunnelProcess = $null
                        $tunnelNextStart = $now.AddSeconds([math]::Min(60, 5 * [math]::Pow(2, $tunnelFailures)))
                        $tunnelFailures = [math]::Min(5, $tunnelFailures + 1)
                    }
                }
            }
            if ($liveUrl) { $tunnelFailures = 0 }
        }

        $webIndex = Join-Path $ao.WebBuildDir 'index.html'
        if (-not (Test-Path -LiteralPath $webIndex)) {
            if ($now -ge $missingBuildAt) {
                Write-GuardLog ('web_build/index.html is missing; run tools\build_web.ps1.')
                $missingBuildAt = $now.AddSeconds(60)
            }
        } elseif (-not (Test-ProcessAlive $godotProcess)) {
            if ($null -ne $godotProcess) {
                $delay = [int][math]::Min(60, 5 * [math]::Pow(2, $godotFailures))
                Write-GuardLog ('Godot server exited; restart in {0}s.' -f $delay)
                $godotNextStart = $now.AddSeconds($delay)
                $godotFailures = [math]::Min(5, $godotFailures + 1)
            }
            $godotProcess = $null
            if (-not (Test-Path -LiteralPath $godotExe)) {
                if ($now -ge $portWarnAt) {
                    Write-GuardLog ('Godot executable not found: {0}' -f $godotExe)
                    $portWarnAt = $now.AddSeconds(60)
                }
            } elseif ($now -ge $godotNextStart) {
                if (Test-PortListening $httpPort) {
                    if ($now -ge $portWarnAt) {
                        Write-GuardLog 'The local web port is already in use; not starting a second server.'
                        $portWarnAt = $now.AddSeconds(30)
                    }
                } else {
                    try {
                        $argsLine = '--headless --path "{0}" -- --hub --admin-token={1} --http-port={2} --room-port-base={3} --data-dir="{4}" --public-url-file="{5}" --no-ngrok --no-profile' -f $ao.GameDir, $ownerToken, $httpPort, $roomPortBase, $dataDir, $ao.PublicUrlFile
                        if ($publicUrl -ne '') { $argsLine += ' --public-url=' + $publicUrl }
                        $serverLog = Join-Path $ao.LogDir 'server.log'
                        $serverErr = Join-Path $ao.LogDir 'server.err.log'
                        $godotProcess = Start-Process -FilePath $godotExe -ArgumentList $argsLine -WorkingDirectory $ao.GameDir -WindowStyle Hidden -RedirectStandardOutput $serverLog -RedirectStandardError $serverErr -PassThru
                        Set-Content -LiteralPath $ao.GodotPid -Value $godotProcess.Id -Encoding ASCII
                        $godotStartedAt = Get-Date
                        $healthFailures = 0
                        Write-GuardLog ('Godot started, pid={0}, public_url={1}' -f $godotProcess.Id, $publicUrl)
                        $godotNextStart = $now.AddSeconds(5)
                    } catch {
                        Write-GuardLog ('Could not start Godot: {0}' -f $_.Exception.Message)
                        $godotProcess = $null
                        $godotNextStart = $now.AddSeconds([math]::Min(60, 5 * [math]::Pow(2, $godotFailures)))
                        $godotFailures = [math]::Min(5, $godotFailures + 1)
                    }
                }
            }
        } else {
            # (a new public address needs no restart: the hub re-reads public_url.txt)
            $uptime = ($now - $godotStartedAt).TotalSeconds
            $healthy = Test-PortListening $httpPort
            if ($healthy) {
                $healthFailures = 0
                $godotFailures = 0
            } elseif ($uptime -gt 30.0) {
                $healthFailures += 1
                if ($healthFailures -ge 3) {
                    Write-GuardLog 'Godot server is not listening; restarting it.'
                    try { Stop-Process -Id $godotProcess.Id -Force -ErrorAction SilentlyContinue } catch { }
                    $godotProcess = $null
                    $godotNextStart = $now.AddSeconds(5)
                    $healthFailures = 0
                }
            }
        }
    } catch {
        Write-GuardLog ('Guard loop error: {0}' -f $_.Exception.Message)
        Start-Sleep -Seconds 2
    }
    Start-Sleep -Seconds 2
}
