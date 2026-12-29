#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$installDir = Join-Path $env:LOCALAPPDATA 'GitHubCopilotZhHans'

Get-CimInstance Win32_Process -Filter "Name = 'node.exe' OR Name = 'powershell.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine -like '*GitHubCopilotZhHans*' } |
    ForEach-Object {
        try { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
    }

$links = @(
    (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\GitHub Copilot 中文.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'GitHub Copilot 中文.lnk')
)
foreach ($link in $links) {
    if (Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link -Force }
}

if (Test-Path -LiteralPath $installDir) {
    Remove-Item -LiteralPath $installDir -Recurse -Force
}

Write-Host '已卸载汉化插件。官方 GitHub Copilot 与原快捷方式保持不变。'
Write-Host '若应用仍在运行，请退出后重新打开官方图标，界面会恢复英文。'
