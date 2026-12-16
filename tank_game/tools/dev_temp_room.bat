@echo off
rem Acelvihar - temporary development room (manual).
rem The permanent web server uses ports 8060/9080 and its own ngrok agent.
rem Stop the permanent server first with: powershell -ExecutionPolicy Bypass -File tools\always_on\always_on_ctl.ps1 -Action stop
title Acelvihar ideiglenes szoba - fejlesztoi mod
set GODOT=%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64_console.exe
set GAME=%~dp0..
if "%ACEL_PORT%"=="" set ACEL_PORT=8060
if "%ACEL_WS_PORT%"=="" set ACEL_WS_PORT=9080
if not exist "%GODOT%" (
  echo Nem talalom a Godot-ot: %GODOT%
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "try { $r = Invoke-WebRequest -UseBasicParsing -Method Head -TimeoutSec 1 'http://127.0.0.1:%ACEL_PORT%/'; if ($r.StatusCode -eq 200) { exit 1 } } catch {}; exit 0"
if errorlevel 1 (
  echo Az allando web szerver mar fut a %ACEL_PORT%-os porton. Allitsd le eloszor:
  echo powershell -ExecutionPolicy Bypass -File "%~dp0always_on\always_on_ctl.ps1" -Action stop
  pause
  exit /b 1
)
if not exist "%~dp0..\.godot\imported" (
  echo Elso inditas: a jatek fajljainak importalasa - 1-2 perc...
  "%GODOT%" --headless --path "%GAME%" --import >nul 2>&1
)
if not exist "%~dp0..\..\web_build\index.html" (
  echo A bongeszos build hianyzik, elkeszitem - 1-2 perc...
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_web.ps1"
)
for /f %%i in ('powershell -NoProfile -ExecutionPolicy Bypass -Command "[guid]::NewGuid().ToString('N').Substring(0,12)"') do set TOKEN=%%i
set HOSTURL=http://localhost:%ACEL_PORT%/?admin=%TOKEN%
if "%ACEL_NOBROWSER%"=="" start "" /min powershell -NoProfile -WindowStyle Hidden -Command "for($i=0;$i -lt 120;$i++){try{Invoke-WebRequest -UseBasicParsing -TimeoutSec 1 'http://localhost:%ACEL_PORT%/' | Out-Null; break}catch{Start-Sleep -Milliseconds 500}}; Start-Process '%HOSTURL%'"
echo.
echo   Ideiglenes fejlesztoi szoba - a bongeszo magatol megnyilik.
echo   Host link: %HOSTURL%
echo   A meghivo linket a lobbiban latod.
echo   Az ablak bezarasa megszunteti a szobat.
echo.
"%GODOT%" --headless --path "%GAME%" -- --dedicated --admin-token=%TOKEN% --http-port=%ACEL_PORT% --ws-port=%ACEL_WS_PORT% %ACEL_EXTRA%
