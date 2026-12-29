# Windows injector: talks to WebView2 CDP on 127.0.0.1 only.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$config = Get-Content -LiteralPath (Join-Path $here 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$dictionary = Get-Content -LiteralPath (Join-Path $here 'dictionary.json') -Raw -Encoding UTF8
$translator = Get-Content -LiteralPath (Join-Path $here 'translator.js') -Raw -Encoding UTF8
$payload = "window.__COPILOT_ZH_DICT__ = $dictionary;`n$translator"
$port = [int]$config.port
$bind = [string]$config.bindAddress
$once = $args -contains '--once'

function Get-CdpTarget {
    $raw = Invoke-WebRequest -UseBasicParsing -Uri "http://${bind}:${port}/json" -TimeoutSec 2
    $targets = $raw.Content | ConvertFrom-Json
    $pages = @($targets | Where-Object { $_.type -eq 'page' -and $_.webSocketDebuggerUrl })
    $preferred = $pages | Where-Object { "$($_.url) $($_.title)" -match 'tauri\.localhost|GitHub Copilot|github' } | Select-Object -First 1
    if ($preferred) { return $preferred }
    return $pages | Select-Object -First 1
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
        # Ignore unrelated events and keep reading until the matching id arrives.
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

$deadline = (Get-Date).AddSeconds(45)
$target = $null
while (-not $target -and (Get-Date) -lt $deadline) {
    try { $target = Get-CdpTarget } catch { Start-Sleep -Milliseconds 400 }
}
if (-not $target) { throw "无法连接本机调试端口 ${bind}:${port}" }

$client = Connect-Cdp $target.webSocketDebuggerUrl
Send-Cdp $client 'Runtime.evaluate' @{ expression = $payload; returnByValue = $true } | Out-Null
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
            try { $target = Get-CdpTarget } catch { Start-Sleep -Milliseconds 400 }
        }
        if (-not $target) { exit 0 }
        $client = Connect-Cdp $target.webSocketDebuggerUrl
    }
}
