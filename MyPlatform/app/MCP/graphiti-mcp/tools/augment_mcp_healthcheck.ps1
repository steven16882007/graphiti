#requires -Version 5.1
param(
  [string]$BaseUrl = 'http://127.0.0.1:8001'
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# 寫入標準化結果 (stdout)
function Write-Result {
  param(
    [string]$Status,
    [string]$Message,
    [hashtable]$Extra
  )
  $obj = @{ status=$Status; message=$Message; extra=$Extra }
  $obj | ConvertTo-Json -Compress -Depth 10 | Write-Output
}

try {
  # 1) 執行一鍵 SSE + initialize 測試
  $testScript = Join-Path $PSScriptRoot 'mcp_http_sse_test.ps1'
  & $testScript -BaseUrl $BaseUrl | Out-Null

  # 2) 讀取最新一筆 log，輸出標準化健康結果
  $logPath = Join-Path (Split-Path $PSScriptRoot -Parent) '.mcp_run_log.jsonl'
  $lines = Get-Content -Path $logPath -ErrorAction Stop
  $last = $lines[-1] | ConvertFrom-Json
  Write-Result -Status 'ok' -Message 'MCP HTTP+SSE initialize succeeded' -Extra @{ lastLog=$last; logPath=$logPath }
} catch {
  Write-Result -Status 'error' -Message $_.Exception.Message -Extra @{ baseUrl=$BaseUrl }
  exit 1
}
