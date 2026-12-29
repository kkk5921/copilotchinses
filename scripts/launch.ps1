#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'Find-Copilot.ps1')
. (Join-Path $here 'Debug-Endpoint.ps1')

function Show-LaunchError([string]$Message) {
    Add-Type -AssemblyName PresentationFramework
    [System.Windows.MessageBox]::Show($Message, 'GitHub Copilot 中文', 'OK', 'Error') | Out-Null
}

$config = Get-Content -LiteralPath (Join-Path $here 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$bind = [string]$config.bindAddress
if (-not $bind) { $bind = '127.0.0.1' }
$exe = $null
$stateFile = Join-Path $here 'install-state.json'
if (Test-Path -LiteralPath $stateFile) {
    $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($state.exe -and (Test-Path -LiteralPath $state.exe)) { $exe = $state.exe }
}
if (-not $exe) { $exe = Find-CopilotInstall }
if (-not $exe) {
    Show-LaunchError '未找到 github.exe。请重新运行 install.ps1。'
    exit 1
}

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

$port = Get-FreeLoopbackPort
$statusFile = Join-Path $here 'inject-status.json'
if (Test-Path -LiteralPath $statusFile) { Remove-Item -LiteralPath $statusFile -Force }

$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--remote-debugging-address=$bind --remote-debugging-port=$port"
$env:COPILOT_ZH_PORT = [string]$port
$env:COPILOT_ZH_EXE = $exe
Start-Process -FilePath $exe | Out-Null

$injectPs = Join-Path $here 'inject.ps1'
$log = Join-Path $here 'inject.log'
$inject = Start-Process -FilePath 'powershell.exe' -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
    '-File', $injectPs, '-Port', "$port", '-StatusFile', $statusFile
) -WorkingDirectory $here -WindowStyle Hidden -RedirectStandardError $log -PassThru

$deadline = (Get-Date).AddSeconds(50)
$status = $null
while ((Get-Date) -lt $deadline) {
    if (Test-Path -LiteralPath $statusFile) {
        try {
            $status = Get-Content -LiteralPath $statusFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($status.ok -eq $true -or $status.ok -eq $false) { break }
        } catch {}
    }
    if ($inject.HasExited -and -not (Test-Path -LiteralPath $statusFile)) { break }
    Start-Sleep -Milliseconds 400
}

if (-not $status -or $status.ok -ne $true) {
    $detail = ''
    if ($status -and $status.error) { $detail = [string]$status.error }
    elseif (Test-Path -LiteralPath $log) { $detail = (Get-Content -LiteralPath $log -Raw -ErrorAction SilentlyContinue) }
    if (-not $detail) { $detail = "未能在 127.0.0.1:$port 确认 Copilot 界面已汉化。" }
    Show-LaunchError "中文界面注入失败。`n$detail`n请完全退出 GitHub Copilot 后重试。Cursor 不会被关闭。"
    exit 1
}
