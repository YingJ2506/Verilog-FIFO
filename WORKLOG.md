# WORKLOG - FIFO_1

> 每次工作結束前更新 | 記錄：思考過程、嘗試失敗方向、決策理由、AI 問答、卡關點

---

## 2025-11-02 | v2.0 基線建立完成

**目標**：完成同步 FIFO v2.0（參數化、FSM、斷言、隨機 TB、Python 分析）

### 思考過程
- 參考 `research/B_Side_Project_Iteration_Checklists.md` F-02~F-06
- v1.0~v1.4 歷史版本已驗證核心功能，v2.0 重點在「工程化、可擴展、可驗證」
- 決策：FSM 用 enum+case、ct 位寬自動計算、脈衝輸出、雙模式 TB

### 執行動作
1. 整理 v1.4 代碼 → 重構為 `fifo_rtl.sv` (FSM、參數化、斷言)
2. 重構 TB → `MODE` 參數切換 directed/random、covergroup、脈衝計數
3. 撰寫 `fifo_verify.py` → 解析 log、檢測 overflow/underflow
4. EDA Playground 驗證：MODE=0/1 皆 PASS、斷言無違規
5. 整理專案結構、撰寫文檔

### 卡關/除錯
- **ct 位寬**：v1.0 用 4 bits 表示 0~16 會溢位 → `$clog2(DEPTH)+1` 自動計算
- **ct 震盪**：`wt_en & rd_en` 同時高時 ct 沒正確更新 → 三條件合併 + else
- **輸出毛刺**：`dout` 直接在 always_ff 賦值 → `dout_r` + assign
- **覆蓋率不支援**：Icarus 不支援 covergroup → 註明需 VCS/Questa

### 待辦
- [ ] 關鍵波型截圖存 `sim/waveforms/`
- [ ] 補齊 `docs/architecture.md`、`waveform_analysis.md`、`design_decisions.md`、`debug_log.md`
- [ ] Git Commit + Tag `v2.0-fifo-sync`
- [ ] 規劃 F-01 非同步灰碼遷移

---

## 2025-08-20 | v1.3~v1.4 重構（回溯記錄）

> 從舊版 README 重建

### 主要修正
| 版本 | 修正 | 驗證 |
|------|------|------|
| v1.3 | FSM enum+case、overflow/underflow 輸出、隨機 TB、MODE 參數 | EDA Playground PASS |
| v1.4 | coding style 優化、LOG_WIDTH 參數化、先判斷後動作 | EDA Playground PASS |

### 關鍵決策
- **FSM 4 狀態**：IDLE/READ_ONLY/WRITE_ONLY/WRITE_READ — 覆蓋所有讀寫組合
- **LOG_WIDTH 參數化**：`$clog2(DEPTH)` 自動適應非 2 次方深度
- **先判斷後動作**：從「動作後更新狀態」改為「預判 full/empty 再更新指標」

---

## 2025-07-08 | v1.2 輸出暫存器 + 斷言導入

### 修正
- `dout` 改為 `dout_r` + `assign dout = dout_r`
- RTL+TB 加入 `assert`：full/empty/ct 一致性
- 隨機 `wt_en`/`rd_en` TB

### 除錯記錄
- **DBG-FIFO-001**：ct 位寬 4 bits 不夠 → 5 bits
- **DBG-FIFO-002**：wt_en & rd_en 同時高時 ct 震盪 → 三條件合併邏輯

---

## 2025-06-30 | v1.1 SystemVerilog 轉換 + 參數化

### 動作
- `.v` → `.sv`
- 參數化 `DATA_WIDTH`、`DEPTH`
- 基本 `assert` 導入

---

## 2025-06-29 | v1.0 基線版本（Verilog）

### 內容
- 同步 FIFO：8-bit、深度 16
- 基本 TB：reset、idle、write、read、同時讀寫、overflow、underflow、reset during active
- EDA Playground 驗證通過

---

## 面試提示卡 (私人備忘，不進 README)

| 題目 | 核心回答 |
|------|----------|
| **為什麼 FSM 用 4 狀態？** | 明確覆蓋 4 種讀寫組合，case 結構無 latch，覆蓋率 bin 1:1 對應 |
| **ct 位寬怎麼決定？** | `$clog2(DEPTH)+1`，DEPTH=16 需 5 bits 表示 0~16，v1.0 用 4 bits 導致 full 卡死 |
| **overflow 為什麼做脈衝？** | 避免 TB 計數器重複計數；pre_overflow 邊緣偵測精確計數 |
| **Python 分析有什麼用？** | 離線安全網：模擬器斷言可能關閉、或 log-only 運行時仍能檢測違規 |
| **非同步遷移重點？** | Gray code 指標、雙級同步器、CDC-safe full/empty 判斷、時序約束 |
| **最難的 Bug？** | ct 位寬不足 + 同時讀寫邏輯錯 → 波型 + $display 定位 → 位寬 + 三條件修正 |

---

## Template for Future Entries

```markdown
## YYYY-MM-DD | Task <ID>: <Task Name>
**目標**: <具體目標>

### 思考過程
- 參考資料 / 規範 / 先前經驗
- 方案比較、關鍵決策

### 執行動作
1. 步驟 1
2. 步驟 2

### 卡關 / 除錯
- **問題**: 現象
- **假設**: 可能原因
- **驗證**: 波型、log、assert、AI
- **修正**: 解法
- **心得**: 學到什麼

### 待辦
- [ ] 項目 1

### Commit 規劃
- `<type>(<scope>): <subject>`

### AI 協助摘要
- 關鍵問答、生成代碼、除錯建議
```