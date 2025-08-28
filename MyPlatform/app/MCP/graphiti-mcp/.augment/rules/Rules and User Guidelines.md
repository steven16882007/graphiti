---
type: "manual"
---

錯誤發生時，請優先透過context7進行查詢，以有效除錯
所有的錯誤，全部使用基本問題徹底解決的方式處理，禁止使用補釘方式作業
建置必要的log檔，以便準確查詢錯誤狀態
除厝時必須建立:
  a.「不重複錯誤」策略 :
    記錄內容：
       指令關鍵參數摘要（URL、方法、是否使用 @file、是否經由 cmd /c、是否使用 --%）
       exit code 與錯誤訊息的關鍵片段（例如「SplattingNotPermitted」「UnrecognizedToken」「nested brace」）
       時間戳
    存放位置：本機專案下簡易檔案，例如 MyPlatform/app/MCP/graphiti-mcp/.mcp_run_log.jsonl
    作用：當遇到相同「錯誤簽名 + 指令型態」時，不再重試同手法，直接切換到備援手法（見下）
  b.內建「穩定手法」的階梯式備援 :
    優先使用「不讓 PowerShell 解析」的手法：使用 PowerShell 的「停止剖析」運算子 --%
    若仍有問題，避免單行混用 cmd 與 PS 管線，改用：
       單獨 cmd 腳本或 .bat 執行（整段都在 cmd 環境）
       或完全使用 PowerShell 原生的 Invoke-RestMethod/Invoke-WebRequest 與 Get-Content -Raw（不使用 curl 別名/可執行檔）
    SSE 取得 endpoint 的穩定方式：不用持續跑的 -N 串流做「一行解析」，改為小腳本：擷取第一個以「data: 」開頭的行，再停止流程
  c.設定退避與不重試規則
    同一錯誤簽名在 5 分鐘內最多允許 1 次重試
    第二次仍失敗就改採下一個備援方式（--% -> PowerShell 原生 HTTP -> cmd 純環境腳本），而非原方式繼續嘗試 
  d.人類可讀的快速摘要與提示
    每次失敗記錄時，輸出簡短可讀建議（例如「PowerShell 將 @ 當作 splatting，請改用 --% 或改用 --data-binary @- 並用管線輸入內容」）
