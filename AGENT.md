# AGENT.md - FIFO_1 專案特有規則（私有，進 Git）

> 本檔僅適用於 `verilog/FIFO_1` 獨立 Git Repo。跨專案通用規則請見 workspace root `AGENT.md`。
> 新 Session 進入本目錄時，優先參考本檔。

---

## 📋 專案現狀（已結案）

| 項目 | 內容 |
|------|------|
| **專案名** | Async Dual-Clock FIFO (Gray-code) |
| **里程碑** | v2.0-fifo-async-gray 已完成並 Tag |
| **RTL 檔案** | `rtl/afifo_rtl.sv`（模組名：`afifo_rtl`） |
| **TB 檔案** | `tb/afifo_tb.sv`（模組名：`afifo_tb`，已加入 Scoreboard） |
| **EDA Playground** | `https://www.edaplayground.com/x/Fxqt` |
| **GitHub Repo** | `https://github.com/YingJ2506/Verilog-FIFO` |
| **Tag** | `v2.0-fifo-async-gray`（已推送） |

---

## 🛠 驗證環境與限制（本專案適用）

| 工具 | 狀態 | 說明 |
|------|------|------|
| **EDA Playground** (Icarus + EPWave) | ✅ 主要驗證平台 | 貼上 `rtl/afifo_rtl.sv` + `tb/afifo_tb.sv`，預設編譯參數即可 |
| **Verilator 5.044** (本地) | ✅ 已驗證通過 | 編譯、模擬、產生 VCD、line/toggle 覆蓋率；不支援 `covergroup` |
| **Yosys 0.37** | ❌ 不直接支援 `.sv` | 預設 Verilog-2005 前端，SystemVerilog 語法（`logic`/`always_ff`）會 syntax error；合成非必要條件，可先不做 |
| **VCS / Questa** | ❌ 無授權 | Functional Coverage (`covergroup`) 需商業工具，可先在 TB 寫好程式碼等未來換工具 |

---

## ✅ 已驗證證據（結案門檻達成）

| 項目 | 結果 |
|------|------|
| RTL 編譯 | ✅ Verilator 通過（7 個 `WIDTHEXPAND`/`WIDTHTRUNC` 警告，非功能性，先保留） |
| Directed Test | ✅ 全部 PASS（reset、寫滿、讀空、overflow/underflow pulse、pointer wrap、stress） |
| Scoreboard | ✅ 自動 PASS（Total compared: 16，Errors: 0，Remaining q: 0） |
| VCD 波型 | ✅ 已產生 `afifo_tb.vcd`，可在 EPWave/GTKWave 開啟 |
| Git Tag | ✅ `v2.0-fifo-async-gray` 已推送 |

---

## ⚠️ TB 進階測試（已暫停）

以下測試在 `tb/afifo_tb.sv` 中保留為註解，**優先推進下一個設計**，不強制立即啟用：
- `random_test`（受限隨機）
- `concurrent read/write`（fork join 並行讀寫）
- `reset-in-process`（寫入途中單域 reset）

如需壓力驗證，可在後續 Session 解開註解，搭配已就緒的 Scoreboard 自動判斷。

---

## 📁 檔案命名規則（本專案）

- RTL：`rtl/afifo_rtl.sv`（模組 `afifo_rtl`）
- TB：`tb/afifo_tb.sv`（模組 `afifo_tb`）
- VCD 輸出：`afifo_tb.vcd`
- Python log 解析器：`py/fifo_verify.py`（目前仍為同步 FIFO 格式，非同步格式待更新）

---

## 🔄 Session 結束收尾（本專案）

1. 確認 RTL 編譯無錯誤 + Directed Test 功能正確 + Scoreboard 自動 PASS（若已實作）
2. 更新 `WORKLOG.md`（思考、除錯、決策、Warning 處理決策）
3. 更新 `CHANGELOG.md`（版本級變更）
4. 同步 `README.md`（呈現已完成工作，不寫待辦清單語氣）
5. 波型截圖存入 `sim/waveforms/`
6. Commit（Conventional Commits，例如 `feat(fifo): ...`）
7. Push 到 `origin/main` + 打 Tag（里程碑達成後）

---

## 🎯 下一步計畫（本專案）

- **優先**：結案，進入下一個設計（UART_1 或 Counter_uvm_1）
- **可選（後續）**：啟用 TB 註解中的進階測試、更新 Python log parser 支援雙時脈格式、加入 Verilator line/toggle 覆蓋率報告、波型截圖補齊 `sim/waveforms/`

---

> 本檔為 FIFO_1 專案特有規則，跨專案通用工作流請見 workspace root `AGENT.md`。