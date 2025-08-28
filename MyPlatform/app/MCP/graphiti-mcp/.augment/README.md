# Augment hooks / tasks for graphiti-mcp

- hooks/augment_tasks.json
  - 定義 Augment 可呼叫的任務：
    - mcp:healthcheck
      - 呼叫 tools/augment_mcp_healthcheck.ps1，輸出 JSON（status ok/error）
    - mcp:test-sse-init
      - 呼叫 tools/mcp_http_sse_test.ps1，執行 GET /sse -> POST initialize
- rules/
  - Rules and User Guidelines.md
  - Check.md

工作區假設：`${workspace}` 指向 D:\Dev\MyPlatform\app\MCP\graphiti-mcp
