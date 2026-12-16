@echo off
rem Acelvihar asztali kliens (Godot 4.7.2) - fejlesztoi es offline kliens; a napi jatekhoz az allando web kliens (Acelvihar parancsikon) szolgal
set GODOT=%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64.exe
if not exist "%~dp0.godot\imported" "%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0." --import
start "" "%GODOT%" --path "%~dp0."
