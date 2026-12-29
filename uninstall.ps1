#Requires -Version 5.1
$installed = Join-Path $env:LOCALAPPDATA 'GitHubCopilotZhHans\uninstall.ps1'
if (Test-Path -LiteralPath $installed) {
    & $installed
} else {
    & (Join-Path $PSScriptRoot 'scripts\uninstall.ps1')
}
