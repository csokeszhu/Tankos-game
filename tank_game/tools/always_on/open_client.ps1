# Opens the local owner web client, starting the background guard first if needed.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'always_on_common.ps1')
$ao = Get-AlwaysOnPaths
Ensure-AlwaysOnDirs $ao

function Show-ClientError {
    param([string]$Message)
    try {
        $ws = New-Object -ComObject WScript.Shell
        $null = $ws.Popup($Message, 15, 'Acelvihar', 48)
    } catch {
    }
    Write-AlwaysOnLog $ao 'client' $Message
}

try {
    $cfg = Read-AlwaysOnConfig $ao
    if ($null -eq $cfg) {
        Show-ClientError ('The server is not installed. Run always_on_install.ps1 first. Logs: ' + $ao.LogDir)
        exit 1
    }
    $token = [string](Get-ConfigValue $cfg 'owner_token' '')
    $httpPort = [int](Get-ConfigValue $cfg 'http_port' 8060)
    if ([string]::IsNullOrWhiteSpace($token)) {
        Show-ClientError ('The owner token is missing from server.json. Logs: ' + $ao.LogDir)
        exit 1
    }

    if (-not (Test-LocalWeb -Port $httpPort)) {
        $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
        Start-Process -FilePath $wscript -ArgumentList ('//nologo "{0}"' -f $ao.StartVbs) -WindowStyle Hidden | Out-Null
        $deadline = (Get-Date).AddSeconds(45)
        while (-not (Test-LocalWeb -Port $httpPort) -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 500
        }
    }

    if (-not (Test-LocalWeb -Port $httpPort)) {
        Show-ClientError ('The web server did not start. Check the logs in: ' + $ao.LogDir)
        exit 1
    }

    $url = 'http://127.0.0.1:{0}/?admin={1}' -f $httpPort, $token
    Start-Process $url
    exit 0
} catch {
    Show-ClientError ('Could not open the web client: ' + $_.Exception.Message)
    exit 1
}
