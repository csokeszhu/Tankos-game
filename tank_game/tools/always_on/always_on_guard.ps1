# Keeps the browser server and the ngrok tunnel alive for the permanent web client.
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
$publicUrl = [string](Get-ConfigValue $cfg 'public_url' '')
$godotExe = [string](Get-ConfigValue $cfg 'godot_exe' $ao.GodotExe)
$ngrokExe = [string](Get-ConfigValue $cfg 'ngrok_exe' '')
if ([string]::IsNullOrWhiteSpace($godotExe)) { $godotExe = $ao.GodotExe }
if ([string]::IsNullOrWhiteSpace($ngrokExe)) {
    $ngrokCommand = Get-Command ngrok -ErrorAction SilentlyContinue
    if ($null -ne $ngrokCommand) { $ngrokExe = $ngrokCommand.Source }
}

Set-Content -LiteralPath $ao.GuardPid -Value $PID -Encoding ASCII
Write-GuardLog ('Guard started, pid={0}, http={1}, rooms from port {2}' -f $PID, $httpPort, $roomPortBase)

$ngrokProcess = $null
$godotProcess = $null
$ngrokFailures = 0
$godotFailures = 0
$ngrokNextStart = Get-Date
$godotNextStart = Get-Date
$godotStartedAt = Get-Date
$healthFailures = 0
$appliedPublicUrl = $null
$portWarnAt = [datetime]::MinValue
$missingBuildAt = [datetime]::MinValue

while ($true) {
    try {
        $now = Get-Date
        $liveUrl = Get-NgrokPublicUrl $httpPort
        if ($liveUrl -and ($liveUrl -ne $publicUrl)) {
            $publicUrl = $liveUrl
            $cfg.public_url = $publicUrl
            Save-AlwaysOnConfig $ao $cfg
            Write-GuardLog ('Public URL updated: {0}' -f $publicUrl)
        }

        if (-not (Test-ProcessAlive $ngrokProcess)) {
            if ($null -ne $ngrokProcess) {
                $delay = [int][math]::Min(60, 5 * [math]::Pow(2, $ngrokFailures))
                Write-GuardLog ('ngrok exited; restart in {0}s.' -f $delay)
                $ngrokNextStart = $now.AddSeconds($delay)
                $ngrokFailures = [math]::Min(5, $ngrokFailures + 1)
            }
            $ngrokProcess = $null
        }
        if (-not $liveUrl -and -not (Test-ProcessAlive $ngrokProcess) -and $now -ge $ngrokNextStart) {
            if (-not (Test-Path -LiteralPath $ngrokExe)) {
                Write-GuardLog ('ngrok executable not found: {0}' -f $ngrokExe)
                $ngrokNextStart = $now.AddSeconds(30)
            } else {
                try {
                    $ngrokLog = Join-Path $ao.LogDir 'ngrok.log'
                    $ngrokErr = Join-Path $ao.LogDir 'ngrok.err.log'
                    $ngrokProcess = Start-Process -FilePath $ngrokExe -ArgumentList ('http {0} --log stdout' -f $httpPort) -WindowStyle Hidden -RedirectStandardOutput $ngrokLog -RedirectStandardError $ngrokErr -PassThru
                    Set-Content -LiteralPath $ao.NgrokPid -Value $ngrokProcess.Id -Encoding ASCII
                    Write-GuardLog ('ngrok started, pid={0}.' -f $ngrokProcess.Id)
                    $ngrokNextStart = $now.AddSeconds(5)
                } catch {
                    Write-GuardLog ('Could not start ngrok: {0}' -f $_.Exception.Message)
                    $ngrokProcess = $null
                    $ngrokNextStart = $now.AddSeconds([math]::Min(60, 5 * [math]::Pow(2, $ngrokFailures)))
                    $ngrokFailures = [math]::Min(5, $ngrokFailures + 1)
                }
            }
        }
        if ($liveUrl) { $ngrokFailures = 0 }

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
                        $argsLine = '--headless --path "{0}" -- --hub --admin-token={1} --http-port={2} --room-port-base={3} --data-dir="{4}" --no-ngrok --no-profile' -f $ao.GameDir, $ownerToken, $httpPort, $roomPortBase, $dataDir
                        if ($publicUrl -ne '') { $argsLine += ' --public-url=' + $publicUrl }
                        $serverLog = Join-Path $ao.LogDir 'server.log'
                        $serverErr = Join-Path $ao.LogDir 'server.err.log'
                        $godotProcess = Start-Process -FilePath $godotExe -ArgumentList $argsLine -WorkingDirectory $ao.GameDir -WindowStyle Hidden -RedirectStandardOutput $serverLog -RedirectStandardError $serverErr -PassThru
                        Set-Content -LiteralPath $ao.GodotPid -Value $godotProcess.Id -Encoding ASCII
                        $godotStartedAt = Get-Date
                        $healthFailures = 0
                        $appliedPublicUrl = $publicUrl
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
            $uptime = ($now - $godotStartedAt).TotalSeconds
            if ($appliedPublicUrl -ne $publicUrl -and $publicUrl -ne '') {
                Write-GuardLog 'Public URL changed; restarting Godot to update the lobby invite link.'
                try { Stop-Process -Id $godotProcess.Id -Force -ErrorAction SilentlyContinue } catch { }
                $godotProcess = $null
                $godotNextStart = $now.AddSeconds(3)
                $healthFailures = 0
            } else {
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
        }
    } catch {
        Write-GuardLog ('Guard loop error: {0}' -f $_.Exception.Message)
        Start-Sleep -Seconds 2
    }
    Start-Sleep -Seconds 2
}
