# Builds the browser version into ..\web_build (served by the host's game on port 8060).
# Usage:  powershell -ExecutionPolicy Bypass -File tank_game\tools\build_web.ps1
$game = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$out = Join-Path (Split-Path -Parent $game) "web_build"
$godot = "$env:USERPROFILE\Godot\Godot_v4.7.2-stable_win64_console.exe"
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -File | Remove-Item -Force
& $godot --headless --path $game --export-release "Web" (Join-Path $out "index.html") 2>&1 | Out-Null
if (-not (Test-Path (Join-Path $out "index.html"))) { throw "Az export nem sikerult" }
# WebGL tweaks (high-performance GPU, no per-frame GPU round trips) must run before the engine creates its context
$patch = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot "webgl_patch.js"))
$html = [System.IO.File]::ReadAllText((Join-Path $out "index.html"))
$html = $html.Replace("<head>", "<head>`n<script>`n" + $patch + "</script>")
[System.IO.File]::WriteAllText((Join-Path $out "index.html"), $html, (New-Object System.Text.UTF8Encoding $false))
# pre-compress (the .pck is left raw: it barely compresses); the in-game web server sends the .gz when the browser accepts gzip
Get-ChildItem $out -File | Where-Object { $_.Extension -in ".wasm", ".js", ".html" } | ForEach-Object {
    $src = [System.IO.File]::OpenRead($_.FullName)
    $dst = [System.IO.File]::Create($_.FullName + ".gz")
    $gz = New-Object System.IO.Compression.GZipStream($dst, [System.IO.Compression.CompressionLevel]::Optimal)
    $src.CopyTo($gz); $gz.Dispose(); $dst.Dispose(); $src.Dispose()
}
Get-ChildItem $out -File | Select-Object Name, @{n = "MB"; e = { [math]::Round($_.Length / 1MB, 1) } } | Format-Table -AutoSize
