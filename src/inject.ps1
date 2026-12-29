# Windows injector: talks only to the Copilot WebView CDP endpoint on 127.0.0.1.
param(
    [int]$Port = 0,
    [string]$StatusFile = ''
)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'Debug-Endpoint.ps1')

$config = Get-Content -LiteralPath (Join-Path $here 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$dictionary = Get-Content -LiteralPath (Join-Path $here 'dictionary.json') -Raw -Encoding UTF8
$translator = Get-Content -LiteralPath (Join-Path $here 'translator.js') -Raw -Encoding UTF8
$payload = "window.__COPILOT_ZH_DICT__ = $dictionary;`n$translator"
if (-not $Port) {
    if ($env:COPILOT_ZH_PORT) { $Port = [int]$env:COPILOT_ZH_PORT }
    else { $Port = [int]$config.port }
}
$bind = [string]$config.bindAddress
if (-not $bind) { $bind = '127.0.0.1' }
$copilotExe = $env:COPILOT_ZH_EXE
$once = $args -contains '--once'
if (-not $StatusFile) { $StatusFile = Join-Path $here 'inject-status.json' }

function Write-Status([bool]$Ok, [string]$ErrorText) {
    $obj = @{
        ok = $Ok
        port = $Port
        bindAddress = $bind
        error = $ErrorText
        checkedAt = (Get-Date).ToString('o')
    } | ConvertTo-Json
    Set-Content -LiteralPath $StatusFile -Value $obj -Encoding UTF8
}

function Connect-Cdp([string]$wsUrl) {
    $ws = New-Object System.Net.WebSockets.ClientWebSocket
    $cts = New-Object System.Threading.CancellationTokenSource
    $ws.ConnectAsync([Uri]$wsUrl, $cts.Token).Wait()
    return @{ Socket = $ws; Cts = $cts; NextId = 1 }
}

function Send-Cdp($client, [string]$method, $params) {
    $id = $client.NextId
    $client.NextId = $id + 1
    $msg = @{ id = $id; method = $method; params = $params } | ConvertTo-Json -Compress -Depth 8
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($msg)
    $segment = New-Object System.ArraySegment[byte] -ArgumentList @(,$bytes)
    $client.Socket.SendAsync($segment, [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $client.Cts.Token).Wait()

    $buffer = New-Object byte[] 1048576
    $builder = New-Object System.Text.StringBuilder
    do {
        $recvSeg = New-Object System.ArraySegment[byte] -ArgumentList @(,$buffer)
        $result = $client.Socket.ReceiveAsync($recvSeg, $client.Cts.Token).Result
        [void]$builder.Append([System.Text.Encoding]::UTF8.GetString($buffer, 0, $result.Count))
    } while (-not $result.EndOfMessage)

    $response = $builder.ToString() | ConvertFrom-Json
    if ($response.id -ne $id) {
        $deadline = (Get-Date).AddSeconds(8)
        while ($response.id -ne $id -and (Get-Date) -lt $deadline) {
            $builder = New-Object System.Text.StringBuilder
            do {
                $recvSeg = New-Object System.ArraySegment[byte] -ArgumentList @(,$buffer)
                $result = $client.Socket.ReceiveAsync($recvSeg, $client.Cts.Token).Result
                [void]$builder.Append([System.Text.Encoding]::UTF8.GetString($buffer, 0, $result.Count))
            } while (-not $result.EndOfMessage)
            $response = $builder.ToString() | ConvertFrom-Json
        }
    }
    if ($response.error) { throw $response.error.message }
    return $response.result
}

function Assert-CopilotEndpoint {
    $listenPid = Get-LoopbackListenProcessId $Port
    if (-not $listenPid) { throw "127.0.0.1:$Port 尚未监听" }
    if (-not $copilotExe) { throw '未提供 GitHub Copilot 路径，已拒绝注入。' }
    if (-not (Test-ProcessOwnedByCopilot $listenPid $copilotExe)) {
        $owner = Get-Process -Id $listenPid -ErrorAction SilentlyContinue
        $ownerName = if ($owner) { $owner.ProcessName } else { "PID $listenPid" }
        throw "端口 127.0.0.1:$Port 属于 $ownerName，不是 GitHub Copilot。已拒绝注入。"
    }
    $target = Get-CopilotCdpTarget $bind $Port
    if (-not $target) {
        throw "127.0.0.1:$Port 的 DevTools 目标不是 GitHub Copilot WebView。"
    }
    return $target
}

function Confirm-Injection($client) {
    $result = Send-Cdp $client 'Runtime.evaluate' @{
        expression = 'Boolean(window.__copilotZhHans && window.__copilotZhHans.dict)'
        returnByValue = $true
    }
    if (-not $result.result.value) {
        throw '词典已发送，但页面没有应用汉化脚本。'
    }
}

try {
    if (-not $Port) { throw '未指定调试端口' }
    $deadline = (Get-Date).AddSeconds(45)
    $target = $null
    $lastError = '等待 Copilot WebView'
    while (-not $target -and (Get-Date) -lt $deadline) {
        try { $target = Assert-CopilotEndpoint } catch {
            $lastError = $_.Exception.Message
            if ($lastError -match '已拒绝注入|未提供 GitHub Copilot') { throw }
            Start-Sleep -Milliseconds 400
        }
    }
    if (-not $target) { throw $lastError }

    $client = Connect-Cdp $target.webSocketDebuggerUrl
    Send-Cdp $client 'Runtime.evaluate' @{ expression = $payload; returnByValue = $true } | Out-Null
    Confirm-Injection $client
    Write-Status $true ''
} catch {
    Write-Status $false $_.Exception.Message
    throw
}

if ($once) {
    $client.Socket.Dispose()
    exit 0
}

while ($true) {
    Start-Sleep -Seconds 2
    try {
        Send-Cdp $client 'Runtime.evaluate' @{ expression = $payload; returnByValue = $true } | Out-Null
    } catch {
        try { $client.Socket.Dispose() } catch {}
        $target = $null
        $retryUntil = (Get-Date).AddSeconds(15)
        while (-not $target -and (Get-Date) -lt $retryUntil) {
            try { $target = Assert-CopilotEndpoint } catch { Start-Sleep -Milliseconds 400 }
        }
        if (-not $target) { exit 0 }
        $client = Connect-Cdp $target.webSocketDebuggerUrl
    }
}
