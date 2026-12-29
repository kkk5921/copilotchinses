#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Find-Copilot.ps1')

$repoRoot = Split-Path $PSScriptRoot -Parent
$installDir = Join-Path $env:LOCALAPPDATA 'GitHubCopilotZhHans'
$exe = Find-CopilotInstall
if (-not $exe) {
    Write-Error '未找到 GitHub Copilot 桌面端。请确认已安装 GitHub.CopilotApp 1.8.0，或把 github.exe 放在默认位置。'
}

$version = Get-CopilotVersion $exe
Write-Host "找到 GitHub Copilot: $exe"
Write-Host "版本: $version"
if ($version -and ($version -notlike '1.8.0*')) {
    Write-Warning "当前版本是 $version，本汉化按 1.8.0 制作。仍会安装，但部分文案可能未覆盖。"
}

New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Copy-Item -Recurse -Force (Join-Path $repoRoot 'src\*') $installDir
Copy-Item -Force (Join-Path $PSScriptRoot 'launch.ps1') (Join-Path $installDir 'launch.ps1')
Copy-Item -Force (Join-Path $PSScriptRoot 'Find-Copilot.ps1') (Join-Path $installDir 'Find-Copilot.ps1')
Copy-Item -Force (Join-Path $PSScriptRoot 'Debug-Endpoint.ps1') (Join-Path $installDir 'Debug-Endpoint.ps1')
Copy-Item -Force (Join-Path $PSScriptRoot 'uninstall.ps1') (Join-Path $installDir 'uninstall.ps1')
Copy-Item -Force (Join-Path $repoRoot 'src\inject.ps1') (Join-Path $installDir 'inject.ps1')

$state = @{
    exe = $exe
    version = $version
    installedAt = (Get-Date).ToString('o')
    installDir = $installDir
} | ConvertTo-Json
Set-Content -LiteralPath (Join-Path $installDir 'install-state.json') -Value $state -Encoding UTF8

$programs = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$shortcutPath = Join-Path $programs 'GitHub Copilot 中文.lnk'
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = 'powershell.exe'
$shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$installDir\launch.ps1`""
$shortcut.WorkingDirectory = $installDir
$shortcut.WindowStyle = 7
$shortcut.Description = '以简体中文界面启动 GitHub Copilot'
$icon = Join-Path (Split-Path $exe -Parent) 'icons\icon.ico'
if (Test-Path -LiteralPath $icon) { $shortcut.IconLocation = $icon }
elseif (Test-Path -LiteralPath $exe) { $shortcut.IconLocation = $exe }
$shortcut.Save()

$desktop = [Environment]::GetFolderPath('Desktop')
$desktopLink = Join-Path $desktop 'GitHub Copilot 中文.lnk'
Copy-Item -Force $shortcutPath $desktopLink

Write-Host ''
Write-Host '安装完成。官方应用文件未被修改。'
Write-Host "开始菜单和桌面已添加快捷方式：GitHub Copilot 中文"
Write-Host '请先完全退出正在运行的 GitHub Copilot，再使用该快捷方式启动。'
Write-Host "卸载：powershell -ExecutionPolicy Bypass -File `"$installDir\uninstall.ps1`""
