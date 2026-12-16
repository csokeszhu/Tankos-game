@echo off
rem Acelvihar - the permanent web server runs in the background and starts at Windows logon.
rem This file only opens the owner web client (same as the desktop shortcut).
start "" "%SystemRoot%\System32\wscript.exe" "%~dp0tools\always_on\open_client.vbs"
exit /b 0
