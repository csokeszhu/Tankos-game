@echo off
rem Acelvihar asztali kliens (Godot 4.7.2) - a jatekhoz mar nem kell, a Szoba_letrehozasa.bat bongeszobol indit
set GODOT=%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64.exe
if not exist "%~dp0.godot\imported" "%USERPROFILE%\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "%~dp0." --import
start "" "%GODOT%" --path "%~dp0."
