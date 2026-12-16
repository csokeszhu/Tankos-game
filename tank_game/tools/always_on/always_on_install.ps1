# One-shot installer wrapper for the permanent browser server.

& (Join-Path $PSScriptRoot 'always_on_ctl.ps1') -Action install
exit $LASTEXITCODE
