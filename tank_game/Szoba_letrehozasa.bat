@echo off
rem Acelvihar - szoba letrehozasa. A szerver ezen a gepen fut (ablak nelkul, konnyitett modban),
rem te bongeszobol jatszol hostkent, a baratok a meghivo linkkel csatlakoznak.
rem Az ablak bezarasa megszunteti a szobat.
title Acelvihar szoba - zard be ezt az ablakot a szoba megszuntetesehez
set GODOT=%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64_console.exe
set GAME=%~dp0.
if "%ACEL_PORT%"=="" set ACEL_PORT=8060
if "%ACEL_WS_PORT%"=="" set ACEL_WS_PORT=9080
if not exist "%GODOT%" (
  echo Nem talalom a Godot-ot: %GODOT%
  pause
  exit /b 1
)
if not exist "%~dp0.godot\imported" (
  echo Elso inditas: a jatek fajljainak importalasa - 1-2 perc...
  "%GODOT%" --headless --path "%GAME%" --import >nul 2>&1
)
if not exist "%~dp0..\web_build\index.html" (
  echo A bongeszos build hianyzik, elkeszitem - 1-2 perc...
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\build_web.ps1"
)
for /f %%i in ('powershell -NoProfile -Command "[guid]::NewGuid().ToString('N').Substring(0,12)"') do set TOKEN=%%i
set HOSTURL=http://localhost:%ACEL_PORT%/?admin=%TOKEN%
rem a bongeszo akkor nyilik meg, amikor a szerver mar valaszol
if "%ACEL_NOBROWSER%"=="" start "" /min powershell -NoProfile -WindowStyle Hidden -Command "for($i=0;$i -lt 120;$i++){try{Invoke-WebRequest -UseBasicParsing -TimeoutSec 1 'http://localhost:%ACEL_PORT%/' | Out-Null; break}catch{Start-Sleep -Milliseconds 500}}; Start-Process '%HOSTURL%'"
echo.
echo   A szoba elindult - a bongeszo magatol megnyilik.
echo   Host link (csak neked, ezen a gepen): %HOSTURL%
echo   A meghivo linket a lobbiban latod - kuldd el a baratoknak.
echo   A szoba megszuntetesehez zard be ezt az ablakot.
echo.
"%GODOT%" --headless --path "%GAME%" -- --dedicated --admin-token=%TOKEN% --http-port=%ACEL_PORT% --ws-port=%ACEL_WS_PORT% %ACEL_EXTRA%
