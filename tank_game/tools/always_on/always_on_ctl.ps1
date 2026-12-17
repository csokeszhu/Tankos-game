param(
    [Parameter(Position = 0)]
    [ValidateSet('install', 'uninstall', 'start', 'stop', 'restart', 'status', 'open', 'rotate-token')]
    [string]$Action = 'status',
    [switch]$Purge
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'always_on_common.ps1')
$ao = Get-AlwaysOnPaths
Ensure-AlwaysOnDirs $ao

function Get-ProcessFromPidFile {
    param([string]$PidFile)
    if (-not (Test-Path -LiteralPath $PidFile)) { return $null }
    try {
        $raw = (Get-Content -LiteralPath $PidFile -Raw -ErrorAction Stop).Trim()
        if ($raw -notmatch '^\d+$') { return $null }
        return (Get-Process -Id ([int]$raw) -ErrorAction SilentlyContinue)
    } catch {
        return $null
    }
}

function Stop-GuardAndChildren {
    $stopped = $false
    if (Stop-TrackedProcess $ao.GuardPid) { $stopped = $true }
    Start-Sleep -Milliseconds 700
    if (Stop-TrackedProcess $ao.GodotPid) { $stopped = $true }
    if (Stop-TrackedProcess $ao.NgrokPid) { $stopped = $true }
    if (Stop-TrackedProcess $ao.TunnelPid) { $stopped = $true }
    Start-Sleep -Milliseconds 400
    # Catch a child that was started just before the guard died.
    if (Stop-TrackedProcess $ao.GodotPid) { $stopped = $true }
    if (Stop-TrackedProcess $ao.NgrokPid) { $stopped = $true }
    if (Stop-TrackedProcess $ao.TunnelPid) { $stopped = $true }
    return $stopped
}

function New-InitialConfig {
    param($Existing)
    $token = [string](Get-ConfigValue $Existing 'owner_token' '')
    if ([string]::IsNullOrWhiteSpace($token)) { $token = New-OwnerToken }

    $httpPort = [int](Get-ConfigValue $Existing 'http_port' 8060)
    if ($httpPort -le 0 -or $httpPort -gt 65535) { $httpPort = 8060 }
    $roomPortBase = [int](Get-ConfigValue $Existing 'room_port_base' 9100)
    if ($roomPortBase -le 0 -or $roomPortBase -gt 65000) { $roomPortBase = 9100 }

    $publicUrl = [string](Get-ConfigValue $Existing 'public_url' '')
    $godotExe = [string](Get-ConfigValue $Existing 'godot_exe' $ao.GodotExe)
    if ([string]::IsNullOrWhiteSpace($godotExe)) { $godotExe = $ao.GodotExe }
    if (-not (Test-Path -LiteralPath $godotExe)) { $godotExe = $ao.GodotExe }

    $ngrokExe = [string](Get-ConfigValue $Existing 'ngrok_exe' '')
    if ([string]::IsNullOrWhiteSpace($ngrokExe) -or -not (Test-Path -LiteralPath $ngrokExe)) {
        $ngrokCommand = Get-Command ngrok -ErrorAction SilentlyContinue
        if ($null -ne $ngrokCommand) { $ngrokExe = $ngrokCommand.Source } else { $ngrokExe = '' }
    }

    $tunnel = Get-TunnelKind $Existing
    $cloudflaredExe = Find-Cloudflared $ao ([string](Get-ConfigValue $Existing 'cloudflared_exe' ''))

    return [pscustomobject]@{
        owner_token = $token
        http_port = $httpPort
        room_port_base = $roomPortBase
        tunnel = $tunnel
        public_url = $publicUrl
        godot_exe = $godotExe
        cloudflared_exe = $cloudflaredExe
        ngrok_exe = $ngrokExe
    }
}

function Ensure-GameReady {
    param([string]$GodotExe)
    $imported = Join-Path $ao.GameDir '.godot\imported'
    if (-not (Test-Path -LiteralPath $imported)) {
        Write-Output 'Importing Godot resources (first run)...'
        $out = Join-Path $ao.LogDir 'import.log'
        $err = Join-Path $ao.LogDir 'import.err.log'
        $argsLine = '--headless --path "{0}" --import' -f $ao.GameDir
        $p = Start-Process -FilePath $GodotExe -ArgumentList $argsLine -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        if ($p.ExitCode -ne 0) {
            throw 'Godot import failed. See the import log in the Acelvihar log directory.'
        }
    }

    $index = Join-Path $ao.WebBuildDir 'index.html'
    if (-not (Test-Path -LiteralPath $index)) {
        Write-Output 'Building the web client (first run)...'
        $out = Join-Path $ao.LogDir 'build_web.log'
        $err = Join-Path $ao.LogDir 'build_web.err.log'
        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argsLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $ao.BuildWebScript
        $p = Start-Process -FilePath $psExe -ArgumentList $argsLine -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
        if ($p.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $index)) {
            throw 'Web build failed. See the build log in the Acelvihar log directory.'
        }
    }
}

function New-ShortcutFile {
    param([string]$Path, [string]$VbsPath, [string]$Description)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($Path)
    $shortcut.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $shortcut.Arguments = '//nologo "' + $VbsPath + '"'
    $shortcut.WorkingDirectory = Split-Path -Parent $VbsPath
    $shortcut.Description = $Description
    $shortcut.Save()
}

function Install-Shortcuts {
    $startup = [Environment]::GetFolderPath('Startup')
    $desktop = [Environment]::GetFolderPath('Desktop')
    $serverShortcut = Join-Path $startup 'Acelvihar Szerver.lnk'
    $clientShortcut = Join-Path $desktop 'Acelvihar.lnk'
    New-ShortcutFile -Path $serverShortcut -VbsPath $ao.StartVbs -Description 'Acelvihar - permanent web server (background)'
    New-ShortcutFile -Path $clientShortcut -VbsPath $ao.OpenClientVbs -Description 'Acelvihar - web client'
    return @($serverShortcut, $clientShortcut)
}

function Remove-Shortcuts {
    $startup = [Environment]::GetFolderPath('Startup')
    $desktop = [Environment]::GetFolderPath('Desktop')
    foreach ($path in @((Join-Path $startup 'Acelvihar Szerver.lnk'), (Join-Path $desktop 'Acelvihar.lnk'))) {
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        }
    }
}

function Start-Guard {
    $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
    Start-Process -FilePath $wscript -ArgumentList ('//nologo "{0}"' -f $ao.StartVbs) -WindowStyle Hidden | Out-Null
}

function Wait-LocalServer {
    param([int]$Port, [int]$Seconds = 45)
    $deadline = (Get-Date).AddSeconds($Seconds)
    do {
        if (Test-LocalWeb -Port $Port) { return $true }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $deadline)
    return $false
}

function Get-ConfiguredPublicUrl {
    $cfg = Read-AlwaysOnConfig $ao
    return [string](Get-ConfigValue $cfg 'public_url' '')
}

function Show-Status {
    $cfg = Read-AlwaysOnConfig $ao
    if ($null -eq $cfg) {
        Write-Output 'Not installed: server.json is missing.'
        return
    }
    $guard = Get-ProcessFromPidFile $ao.GuardPid
    $godot = Get-ProcessFromPidFile $ao.GodotPid
    $tunnelKind = Get-TunnelKind $cfg
    $tunnelProc = Get-ProcessFromPidFile $ao.TunnelPid
    if ($null -eq $tunnelProc) { $tunnelProc = Get-ProcessFromPidFile $ao.NgrokPid }
    $httpPort = [int](Get-ConfigValue $cfg 'http_port' 8060)
    $roomPortBase = [int](Get-ConfigValue $cfg 'room_port_base' 9100)
    Write-Output ('Guard : ' + $(if ($null -ne $guard) { 'running (pid ' + $guard.Id + ')' } else { 'not running' }))
    Write-Output ('Godot : ' + $(if ($null -ne $godot) { 'running (pid ' + $godot.Id + ')' } else { 'not running' }))
    Write-Output ('Tunnel: ' + $tunnelKind + ', ' + $(if ($null -ne $tunnelProc) { 'running (pid ' + $tunnelProc.Id + ')' } else { 'not running' }))
    Write-Output ('Local : http://127.0.0.1:{0}/  (listening={1})' -f $httpPort, (Test-PortListening $httpPort))
    Write-Output ('Rooms : local game servers from port {0} (one per open room)' -f $roomPortBase)
    $profileDir = Join-Path $ao.DataDir 'profiles'
    $profileCount = 0
    if (Test-Path -LiteralPath $profileDir) { $profileCount = @(Get-ChildItem -LiteralPath $profileDir -Filter '*.json').Count }
    Write-Output ('Data  : {0}  (profiles: {1})' -f $ao.DataDir, $profileCount)
    $live = Get-TunnelPublicUrl $cfg $httpPort
    if ($live) {
        Write-Output ('Public: ' + $live)
    } elseif ($tunnelKind -eq 'ngrok') {
        Write-Output ('Public: ' + (Get-ConfiguredPublicUrl) + '  (last known)')
    } else {
        Write-Output ('Public: none yet - the ' + $tunnelKind + ' tunnel is not connected (see ' + $tunnelKind + '.err.log in the log directory)')
    }
    Write-Output ('Config: ' + $ao.ConfigPath)
    Write-Output ('Logs  : ' + $ao.LogDir)
}

try {
    switch ($Action) {
        'install' {
            $null = Stop-GuardAndChildren
            if (Test-PortListening 8060) {
                throw 'Port 8060 is in use. Close a running manual room, then run install again.'
            }

            $existing = Read-AlwaysOnConfig $ao
            $cfg = New-InitialConfig $existing
            Save-AlwaysOnConfig $ao $cfg

            if (-not (Test-Path -LiteralPath $cfg.godot_exe)) {
                throw ('Godot executable not found: ' + $cfg.godot_exe)
            }
            if ($cfg.tunnel -eq 'cloudflare' -and [string]::IsNullOrWhiteSpace($cfg.cloudflared_exe)) {
                Write-Output ('Warning: cloudflared was not found (expected at ' + $ao.CloudflaredLocal + '). The local web client will still work.')
            }
            if ($cfg.tunnel -eq 'ngrok' -and [string]::IsNullOrWhiteSpace($cfg.ngrok_exe)) {
                Write-Output 'Warning: ngrok was not found. The local web client will still work.'
            }
            Ensure-GameReady $cfg.godot_exe
            $shortcuts = Install-Shortcuts
            Start-Guard
            if (-not (Wait-LocalServer -Port ([int]$cfg.http_port) -Seconds 60)) {
                throw 'The local web server did not start. See the Acelvihar log directory.'
            }

            $publicUrl = ''
            for ($i = 0; $i -lt 40; $i++) {
                $publicUrl = Get-TunnelPublicUrl $cfg ([int]$cfg.http_port)
                if ($publicUrl) { break }
                Start-Sleep -Milliseconds 500
                $cfg = Read-AlwaysOnConfig $ao
            }
            if (-not $publicUrl -and $cfg.tunnel -eq 'ngrok') {
                $publicUrl = Get-ConfiguredPublicUrl
            }
            if (-not $publicUrl) {
                Write-Output 'Warning: no public URL yet. Check the tunnel logs; the local client works.'
            }
            Write-Output 'Install complete. The server starts automatically at logon.'
            Write-Output 'Owner client: use the "Acelvihar" desktop shortcut.'
            if ($publicUrl) { Write-Output ('Public link: ' + $publicUrl) }
            Show-Status
        }
        'uninstall' {
            $null = Stop-GuardAndChildren
            Remove-Shortcuts
            if ($Purge) {
                if (Test-Path -LiteralPath $ao.ConfigPath) { Remove-Item -LiteralPath $ao.ConfigPath -Force -ErrorAction SilentlyContinue }
                if (Test-Path -LiteralPath $ao.LogDir) { Remove-Item -LiteralPath $ao.LogDir -Recurse -Force -ErrorAction SilentlyContinue }
            }
            Write-Output 'Uninstalled. The background server is stopped and the shortcuts were removed.'
            if (-not $Purge) { Write-Output 'Config and logs were kept. Use -Purge to remove them too.' }
        }
        'start' {
            $cfg = Read-AlwaysOnConfig $ao
            if ($null -eq $cfg) { throw 'Not installed: run always_on_install.ps1 first.' }
            Start-Guard
            if (-not (Wait-LocalServer -Port ([int](Get-ConfigValue $cfg 'http_port' 8060)) -Seconds 60)) {
                throw 'The server did not start. See the Acelvihar log directory.'
            }
            Show-Status
        }
        'stop' {
            $stopped = Stop-GuardAndChildren
            Write-Output $(if ($stopped) { 'Background server stopped.' } else { 'Background server was not running.' })
        }
        'restart' {
            $null = Stop-GuardAndChildren
            $cfg = Read-AlwaysOnConfig $ao
            if ($null -eq $cfg) { throw 'Not installed: run always_on_install.ps1 first.' }
            Start-Guard
            if (-not (Wait-LocalServer -Port ([int](Get-ConfigValue $cfg 'http_port' 8060)) -Seconds 60)) {
                throw 'The server did not start. See the Acelvihar log directory.'
            }
            Show-Status
        }
        'status' {
            Show-Status
        }
        'open' {
            $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
            Start-Process -FilePath $wscript -ArgumentList ('//nologo "{0}"' -f $ao.OpenClientVbs) -WindowStyle Hidden | Out-Null
        }
        'rotate-token' {
            $cfg = Read-AlwaysOnConfig $ao
            if ($null -eq $cfg) { throw 'Not installed: run always_on_install.ps1 first.' }
            $cfg.owner_token = New-OwnerToken
            Save-AlwaysOnConfig $ao $cfg
            $null = Stop-GuardAndChildren
            Start-Guard
            $httpPort = [int](Get-ConfigValue $cfg 'http_port' 8060)
            if (-not (Wait-LocalServer -Port $httpPort -Seconds 60)) {
                throw 'The server did not restart. See the Acelvihar log directory.'
            }
            Write-Output 'Owner token rotated. The desktop shortcut and web client read the new token automatically.'
        }
    }
} catch {
    Write-Error $_.Exception.Message
    exit 1
}
