#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'Find-Copilot.ps1')

$config = Get-Content -LiteralPath (Join-Path $here 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$port = [int]$config.port
$bind = $config.bindAddress
$exe = $null
$stateFile = Join-Path $here 'install-state.json'
if (Test-Path -LiteralPath $stateFile) {
    $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($state.exe -and (Test-Path -LiteralPath $state.exe)) { $exe = $state.exe }
}
if (-not $exe) { $exe = Find-CopilotInstall }
if (-not $exe) { throw '未找到 github.exe' }

$running = Get-Process -Name 'github' -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and ($_.Path -ieq $exe) }
if ($running) {
    Add-Type -AssemblyName PresentationFramework
    $answer = [System.Windows.MessageBox]::Show(
        "GitHub Copilot 已在运行。需要先退出，再以中文界面重新启动。`n是否现在退出并重新启动？",
        'GitHub Copilot 中文',
        'YesNo',
        'Question'
    )
    if ($answer -ne 'Yes') { exit 0 }
    $running | ForEach-Object { $_.CloseMainWindow() | Out-Null }
    Start-Sleep -Seconds 2
    Get-Process -Name 'github' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and ($_.Path -ieq $exe) } |
        Stop-Process -Force
    Start-Sleep -Seconds 1
}

$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--remote-debugging-address=$bind --remote-debugging-port=$port"
Start-Process -FilePath $exe | Out-Null

$injectPs = Join-Path $here 'inject.ps1'
$log = Join-Path $here 'inject.log'
Start-Process -FilePath 'powershell.exe' -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $injectPs
) -WorkingDirectory $here -WindowStyle Hidden -RedirectStandardError $log | Out-Null
