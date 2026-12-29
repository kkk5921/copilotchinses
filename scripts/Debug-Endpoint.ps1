# Helpers for choosing a free localhost port and proving it belongs to Copilot.
function Get-FreeLoopbackPort {
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $listener.Start()
    try {
        return [int]$listener.LocalEndpoint.Port
    } finally {
        $listener.Stop()
    }
}

function Get-LoopbackListenProcessId([int]$Port) {
    try {
        $conn = Get-NetTCPConnection -LocalAddress '127.0.0.1' -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($conn) { return [int]$conn.OwningProcess }
    } catch {}

    $lines = netstat -ano -p tcp | Select-String -Pattern (":$Port\s+")
    foreach ($line in $lines) {
        $text = $line.ToString()
        if ($text -match 'LISTENING\s+(\d+)\s*$' -and $text -match '127\.0\.0\.1') {
            return [int]$Matches[1]
        }
    }
    return $null
}

function Test-ProcessOwnedByCopilot([int]$ProcessId, [string]$CopilotExe) {
    $current = $ProcessId
    for ($i = 0; $i -lt 8 -and $current; $i++) {
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$current" -ErrorAction SilentlyContinue
        if (-not $proc) { return $false }
        $name = [string]$proc.Name
        $path = [string]$proc.ExecutablePath
        if ($name -match '^(Cursor|Code)\.exe$') { return $false }
        if ($path -and $CopilotExe -and ($path -ieq $CopilotExe)) { return $true }
        if ($name -ieq 'github.exe' -and $path -and $CopilotExe -and ($path -ieq $CopilotExe)) { return $true }
        $current = [int]$proc.ParentProcessId
    }
    return $false
}

function Test-CopilotCdpTarget($Target) {
    if (-not $Target) { return $false }
    if (-not $Target.webSocketDebuggerUrl) { return $false }
    if ($Target.type -and $Target.type -ne 'page' -and $Target.type -ne 'webview') { return $false }
    $haystack = "$($Target.url) $($Target.title) $($Target.description)"
    if ($haystack -match 'Cursor|vscode|chrome-extension:' -and $haystack -notmatch 'GitHub Copilot|tauri\.localhost') {
        return $false
    }
    return $haystack -match 'tauri\.localhost|tauri://|GitHub Copilot'
}

function Get-CopilotCdpTarget([string]$BindAddress, [int]$Port) {
    $raw = Invoke-WebRequest -UseBasicParsing -Uri "http://${BindAddress}:${Port}/json" -TimeoutSec 2
    $targets = $raw.Content | ConvertFrom-Json
    foreach ($target in @($targets)) {
        if (Test-CopilotCdpTarget $target) { return $target }
    }
    return $null
}
