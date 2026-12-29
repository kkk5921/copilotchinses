# Locates GitHub Copilot desktop 1.8.0 without reading credentials or chat data.
function Find-CopilotInstall {
    $hints = @(
        'D:\18036\github\GitHub Copilot\github.exe',
        (Join-Path $env:LOCALAPPDATA 'Programs\GitHub Copilot\github.exe'),
        (Join-Path $env:LOCALAPPDATA 'GitHub Copilot\github.exe'),
        (Join-Path ${env:ProgramFiles} 'GitHub Copilot\github.exe')
    )

    $regPaths = @(
        'HKCU:\SOFTWARE\GitHub Inc.\GitHub Copilot',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\GitHub Copilot'
    )
    foreach ($reg in $regPaths) {
        if (Test-Path $reg) {
            $item = Get-ItemProperty $reg -ErrorAction SilentlyContinue
            foreach ($name in @('(default)', 'InstallLocation', 'InstallDir', 'DisplayIcon')) {
                $value = $null
                if ($name -eq '(default)') { $value = $item.'(default)' }
                else { $value = $item.$name }
                if (-not $value) { continue }
                $clean = $value.ToString().Trim('"')
                if ($clean -like '*.exe') {
                    $dir = Split-Path $clean -Parent
                    $exe = Join-Path $dir 'github.exe'
                    if (Test-Path $exe) { $hints = @($exe) + $hints }
                } else {
                    $exe = Join-Path $clean 'github.exe'
                    if (Test-Path $exe) { $hints = @($exe) + $hints }
                }
            }
        }
    }

    foreach ($hint in $hints) {
        if ($hint -and (Test-Path -LiteralPath $hint)) {
            return (Resolve-Path -LiteralPath $hint).Path
        }
    }
    return $null
}

function Get-CopilotVersion([string]$ExePath) {
    try {
        return (Get-Item -LiteralPath $ExePath).VersionInfo.ProductVersion
    } catch {
        return $null
    }
}
