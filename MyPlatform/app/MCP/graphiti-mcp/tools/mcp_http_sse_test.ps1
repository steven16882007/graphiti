#requires -Version 5.1
param(
  [string]$BaseUrl = 'http://127.0.0.1:8001'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Paths
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir '..')).Path
$LogPath = Join-Path $RepoRoot '.mcp_run_log.jsonl'

# Ensure log file exists
if (-not (Test-Path $LogPath)) {
  New-Item -ItemType File -Path $LogPath -Force | Out-Null
}

function Write-LogJson {
  param([hashtable]$Entry)
  $Entry.timestamp = [DateTimeOffset]::UtcNow.ToString('o')
  $line = ($Entry | ConvertTo-Json -Compress -Depth 10)
  Add-Content -Path $LogPath -Value $line -Encoding UTF8
}

function New-Signature {
  param(
    [string]$Method,
    [string]$Url,
    [string]$Via,
    [string]$ErrorSnippet
  )
  $raw = "$Method|$Url|$Via|$ErrorSnippet"
  $bytes = [Text.Encoding]::UTF8.GetBytes($raw)
  $hash = (New-Object -TypeName System.Security.Cryptography.SHA256Managed).ComputeHash($bytes)
  -join ($hash | ForEach-Object { $_.ToString('x2') })
}

function Should-SkipRetry {
  param(
    [string]$Signature,
    [int]$Minutes = 5
  )
  if (-not (Test-Path $LogPath)) { return $false }
  $cutoff = [DateTimeOffset]::UtcNow.AddMinutes(-$Minutes)
  $lines = Get-Content -Path $LogPath -ErrorAction SilentlyContinue
  foreach ($line in $lines) {
    try {
      $obj = $line | ConvertFrom-Json -ErrorAction Stop
      if ($obj.signature -eq $Signature) {
        $t = [DateTimeOffset]::Parse($obj.timestamp)
        if ($t -ge $cutoff) { return $true }
      }
    } catch { }
  }
  return $false
}

function Get-SseEndpoint {
  param([string]$Base)
  $url = "$Base/sse"
  $entry = @{ action='GET_SSE'; method='GET'; url=$url; via='curl.exe'; params=@{ accept='text/event-stream'; max_time=3 } }
  try {
    # Use curl.exe with short timeout to capture initial endpoint line
    $output = curl.exe -s -N --max-time 3 -H "Accept: text/event-stream" $url
    $entry.outputPreview = ($output -split "`n" | Select-Object -First 5) -join "\n"
    $line = ($output -split "`r?`n") | Where-Object { $_ -match '^data:\s*' } | Select-Object -First 1
    if (-not $line) { throw "No 'data:' line received from $url" }
    $endpoint = $line.Substring(5).TrimStart(':').Trim()
    $entry.status = 'OK'
    Write-LogJson $entry
    return $endpoint
  } catch {
    $err = $_.Exception.Message
    $sig = New-Signature -Method 'GET' -Url $url -Via 'curl.exe' -ErrorSnippet $err
    $entry.status = 'ERROR'; $entry.error = $err; $entry.signature = $sig
    Write-LogJson $entry
    if (Should-SkipRetry -Signature $sig) { throw "Repeated GET_SSE error: $err" }
    throw
  }
}

function Post-Initialize {
  param(
    [string]$MessagesUrl,
    [string]$ClientName = 'augment',
    [string]$ClientVersion = 'local'
  )
  $payload = @{ jsonrpc='2.0'; id='1'; method='initialize'; params=@{ capabilities=@{}; clientInfo=@{ name=$ClientName; version=$ClientVersion } } }
  $json = ($payload | ConvertTo-Json -Compress -Depth 10)

  # Attempt 1: PowerShell native Invoke-WebRequest
  $entry = @{ action='POST_INITIALIZE'; method='POST'; url=$MessagesUrl; via='Invoke-WebRequest'; params=@{ contentType='application/json'; accept='application/json, text/event-stream' } }
  try {
    $resp = Invoke-WebRequest -Method Post -Uri $MessagesUrl -ContentType 'application/json' -Headers @{ Accept='application/json, text/event-stream' } -Body $json -TimeoutSec 10
    $entry.statusCode = [int]$resp.StatusCode
    $entry.status = 'OK'
    $entry.bodyPreview = ($resp.Content | Select-Object -First 1)
    Write-LogJson $entry
    return $resp
  } catch {
    $err = $_.Exception.Message
    $sig = New-Signature -Method 'POST' -Url $MessagesUrl -Via 'Invoke-WebRequest' -ErrorSnippet $err
    $entry.status = 'ERROR'; $entry.error = $err; $entry.signature = $sig
    Write-LogJson $entry
    if (Should-SkipRetry -Signature $sig) { throw "Repeated POST error (IWR): $err" }
  }

  # Attempt 2: curl.exe with stop parsing (--%) and temp file
  $tmp = [IO.Path]::GetTempFileName()
  [IO.File]::WriteAllText($tmp, $json, [Text.Encoding]::UTF8)
  $entry2 = @{ action='POST_INITIALIZE'; method='POST'; url=$MessagesUrl; via='curl.exe --%'; params=@{ data='@file'; contentType='application/json'; accept='application/json, text/event-stream' } }
  try {
    $args = @('--%','-i','-X','POST', $MessagesUrl, '-H','Accept: application/json, text/event-stream','-H','Content-Type: application/json','--data-binary',"@$tmp")
    $raw = & curl.exe @args
    $entry2.status = 'OK'; $entry2.bodyPreview = ($raw -split "`r?`n`r?`n" | Select-Object -Last 1)
    Write-LogJson $entry2
    return $raw
  } catch {
    $err = $_.Exception.Message
    $sig = New-Signature -Method 'POST' -Url $MessagesUrl -Via 'curl.exe --%' -ErrorSnippet $err
    $entry2.status = 'ERROR'; $entry2.error = $err; $entry2.signature = $sig
    Write-LogJson $entry2
    if (Should-SkipRetry -Signature $sig) { throw "Repeated POST error (curl): $err" }
    throw
  } finally {
    try { Remove-Item $tmp -Force -ErrorAction SilentlyContinue } catch {}
  }
}

# ---- Main flow ----
Write-Host "[MCP HTTP+SSE Test] BaseUrl = $BaseUrl"
$endpoint = Get-SseEndpoint -Base $BaseUrl
Write-Host "[SSE] endpoint = $endpoint"
if (-not $endpoint) { throw 'Failed to obtain SSE endpoint' }

# Normalize messages URL
if ($endpoint -notmatch '^https?://') {
  $messagesUrl = "$BaseUrl$endpoint"
} else {
  $messagesUrl = $endpoint
}
Write-Host "[POST] messages URL = $messagesUrl"

$resp = Post-Initialize -MessagesUrl $messagesUrl
Write-Host "[DONE] POST initialize sent. Check log: $LogPath"
