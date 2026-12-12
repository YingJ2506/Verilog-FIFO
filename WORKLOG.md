# WORKLOG - FIFO_1

> 每次工作結束前更新 | 記錄：思考過程、嘗試失敗方向、決策理由、AI 問答、卡關點

---

## 2026-12-09 | Async FIFO Gray Pointer 學習與 RTL 改版

**目標**：把原本跨 clock domain 同步 binary counter 的 FIFO，逐步改為 Gray pointer 非同步 FIFO；釐清 reset、位寬、旗標和 pointer 的設計方式。

### 思考過程與問題釐清
- `logic` 是 SystemVerilog 四態型別，不代表一定推導 Flip-Flop；`reg` 名稱也不代表硬體一定是 register。硬體型態由 `always_ff`、`always_comb`、`assign` 等行為描述決定。
- 未指定範圍的 `logic` 是 1 bit；若需要表示更大數值範圍，需明確指定向量位寬。
- Reset assertion 是進入 reset，deassertion 是釋放 reset。採 asynchronous assert、synchronous deassert；兩個 clock domain 各自用自己的 clock 同步釋放 reset。
- 下游 write/read logic 和各自的 synchronizer 必須以 local synchronized reset 作為 reset event/condition；reset synchronizer 本身才由外部 reset 非同步清除。
- 舊 `wt_ct` / `rd_ct` 是累計接受操作的 extended pointer 概念，不是單獨的 occupancy count；在 power-of-two depth 下，低位與舊 `wt_p` / `rd_p` 重複。
- 新設計保留本地 binary pointer：低位索引 memory，完整 pointer 包含 wrap bit；Gray pointer 用於跨域同步。
- Gray 轉換公式：`gray = binary ^ (binary >> 1)`。相鄰 Gray code 僅一個 bit 變化。
- Binary full 可理解為低位地址相同、wrap bit 不同；Gray full 不能直接照搬，標準 power-of-two FIFO 需反轉同步 read Gray pointer 的最高兩位後比較。
- `full` / `empty` 是目前旗標；`full_next` / `empty_next` 是下個本地 clock edge 要存入的候選值。
- `wt_fire = wt_en && !full`、`rd_fire = rd_en && !empty` 是交易接受條件的命名，不是新增的協定。
- Pointer 只在 fire 時前進；full/empty 每個本地 clock 都要重算，因為同步器傳來的對側 pointer 可能在本地沒有交易時改變。

### RTL 迭代與除錯
1. 將 reset interface 改為 `wt_rst_n` / `rd_rst_n`，加入各自的兩級 reset synchronizer。
2. 修正下游 reset block 的 sensitivity list，使其監看 `wt_rst_sync_n` / `rd_rst_sync_n`，而非外部 reset。
3. 開始以 `wbin/rbin`、`wgray/rgray` 和跨域 Gray synchronizer 替換 binary counter crossing。
4. 修正 Gray pointer 不應用作 memory index；memory address 應取 binary pointer 低位。
5. 加入 binary next pointer，再從 next pointer 計算 Gray next。
6. 將 `full` / `empty` 更新移出 fire 條件，改為每拍更新；pointer 與 memory 操作仍受 fire 控制。
7. Overflow/underflow 只在有請求且 full/empty 擋住時 pulse。
8. DEPTH 限制改為至少 4 且為 2 的冪次，以符合目前 Gray full 比較公式的切片及 wrap 假設。
9. 發現並修正過 DEPTH guard 條件反向的問題；最新 RTL 靜態檢視中條件已是非法 depth 才 `$fatal`。

### 當前狀態
- 最新 `rtl/fifo_rtl.sv` 靜態檢視：binary/Gray pointer、同步器方向、memory address、next flag 更新方向已大致一致。
- 尚未執行最新 RTL 的編譯、模擬或綜合；目前不能標示功能驗證 PASS。
- reset policy 仍需確保兩個 clock domain 以協定方式共同 reset/flush。

### 待辦
- [ ] 用可用的 SystemVerilog simulator/linter 編譯最新 RTL。
- [ ] 建立最小 directed test：reset、單筆讀寫、滿/空、pointer wrap。
- [ ] 加入 scoreboard 驗證資料順序及內容。
- [ ] 驗證 overflow/underflow pulse、同時讀寫與不同 clock ratio。
- [ ] 加入 Gray transition、pointer/flag 與交易性質 assertion。
- [ ] 確認同步器 attributes、CDC constraints、dual-clock memory inference。
- [ ] 功能驗證完成後進行 synthesis/STA/PPA 評估。

### 詳細紀錄
- `local_ref/async_fifo_gray_pointer_learning_2026-12-09.md`

---

## 2026-12-12 | Testbench 同步更新至 Async Gray FIFO

**目標**：將 `tb/fifo_tb.sv` 從同步 FIFO 版本更新為配合 `afifo_rtl_1` (非同步 Gray-code FIFO) 的驗證環境。

### 修改內容
1. **Reset 介面**：`wt_rst/rd_rst` (active-high) → `wt_rst_n/rd_rst_n` (active-low)，對應 RTL 兩域獨立 reset synchronizer。
2. **Reset Task 重構**：
   - 新增 `reset_wt_domain()` / `reset_rd_domain()` 單域 reset
   - `reset_afifo()` 雙域同步 reset，並等待 10 cycles 讓 synchronizer 穩定
3. **訊號引用修正**：
   - `dut1.wt_p` → `dut1.wbin[3:0]` (memory address)
   - `dut1.wt_ct` → `dut1.wbin` (complete 5-bit pointer)
   - `dut1.rd_p` → `dut1.rbin[3:0]`
   - `dut1.rd_ct` → `dut1.rbin`
4. **Display 增強**：加入 `wgray`/`rgray`/`rgray_sync`/`wgray_sync` 觀測，利於 CDC 除錯。
5. **Assertion 修正**：`dut1.wbin[3:0] < DEPTH` / `dut1.rbin[3:0] < DEPTH` 驗證 address 範圍。
6. **保留進階測試**：`random_test`、concurrent read/write、reset-in-process 保留為註解，後續啟用。

### 驗證目標
- Directed test：reset、單筆讀寫、寫滿/讀空、overflow/underflow pulse、pointer wrap
- 時脈比 100MHz/71.43MHz 下跨域同步正確性
- Gray code 單 bit 變化、同步器延遲可觀測

### 待驗證
- [ ] EDA Playground 編譯通過 (Icarus + `-assert svaext -g2012`)
- [ ] Directed test 全部 PASS
- [ ] Scoreboard 自動 PASS/FAIL
- [ ] 啟用 random/concurrent test 驗證壓力場景

---

## 2026-12-12 | Scoreboard 加入 TB (自動化 PASS/FAIL)

**目標**：在 `tb/afifo_tb.sv` 加入 SystemVerilog Scoreboard class，取代人工查看 `$display` 判斷 PASS/FAIL。

### 修改內容
1. **新增 `afifo_scoreboard` class**：
   - `wr_q [$]`：write domain 佇列，預期資料進隊
   - `write_predict(data)`：寫端 `wt_en && !full` 時進隊
   - `check_read(actual)`：讀端 `rd_en && !empty` 時出隊比對 `dout`
   - `clear()`：重置佇列與錯誤計數（配合 `reset_afifo` 呼叫）
   - `report()`：列出 total compared、errors、remaining queue、PASS/FAIL 結果
2. **TB 連接**：
   - `always @(posedge wt_clk)`：`wt_en && !full` → `sb.write_predict(din)`
   - `always @(posedge rd_clk)`：`rd_en && !empty` → `#1; sb.check_read(dout)`（#1 讓 registered output NBA 穩定）
3. **測試流程**：`reset_afifo()` 結尾呼叫 `sb.clear()`，確保各測試階段獨立
4. **結束報告**：`$finish` 前呼叫 `sb.report()`，輸出 Scoreboard PASS/FAIL

### 驗證目標
- 資料完整性：每筆寫入資料與讀出資料一致、順序正確
- 自動化判斷：不靠人工查看波型，Scoreboard 自動 PASS/FAIL
- 雙時脈：write queue 在 `wt_clk` 進隊、read check 在 `rd_clk` 出隊

### 待驗證
- [ ] EDA Playground 編譯通過 (Icarus + `-assert svaext -g2012`) — 已驗證
- [ ] Directed test 全部 PASS — 已驗證
- [ ] Scoreboard 自動 PASS/FAIL — 已驗證
- [ ] 啟用 random/concurrent test 驗證壓力場景 — 已暫停，優先推進下一個設計

---

## 2026-12-12 | Verilator 本地驗證完成，專案結案門檻達成

**目標**：在本地 Verilator 環境驗證 RTL 編譯與模擬功能，確認 afifo_1 可結案進入下一個設計。

### 驗證結果
- **編譯**：`verilator --prefix Vsim --binary --build-jobs 0 --build --trace-vcd --quiet-build -Wno-fatal --timescale 1ns/1ns design.sv testbench.sv` 通過
- **模擬**：`obj_dir/Vsim --lint-only` 執行完畢，`$finish at 3us`
- **Scoreboard**：Total compared: 16，Errors: 0，Remaining q: 0，**RESULT: PASS**
- **波型**：VCD 檔案 `afifo_tb.vcd` 已產生，可在 EPWave/GTKWave 開啟

### Verilator Warning 處理決策
共 7 個 `WIDTHEXPAND` / `WIDTHTRUNC` warning，全部屬於 Verilog 隱性位元寬度對齊，**不影響功能正確性**。
- `design.sv:43` `wbin_next = wbin + wt_fire` (1-bit 隱性擴展到 5-bit)
- `design.sv:93` `rbin_next = rbin + rd_fire` (同上)
- `design.sv:153/161` `assert (wbin[3:0] < DEPTH)` / `assert (rbin[3:0] < DEPTH)` (4-bit vs 32-bit parameter)
- `testbench.sv:160` `rand_data = ($urandom(seed)) & ((1<<WIDTH)-1)` (32-bit 截斷到 8-bit)
- `testbench.sv:358/365` `assert (dut1.wbin[3:0] < DEPTH)` / `assert (dut1.rbin[3:0] < DEPTH)` (同上)

**決策**：先不補寫位寬顯式轉換，保留為面試/技術討論素材（可說明「我知道位寬問題，選擇先不強迫改，因為不影響功能」）。

### 進階測試暫停
TB 中 `random_test`、`concurrent read/write`、`reset-in-process` 保留註解狀態，優先推進下一個設計 (UART_1 / Counter_uvm_1)，後續若需壓力驗證再回頭解開。

### 結案門檻達成
| 項目 | 狀態 |
|------|------|
| RTL 編譯無錯誤 | ✅ |
| Directed Test 功能正確 | ✅ |
| Scoreboard 自動 PASS | ✅ |
| Verilator 可執行 + VCD 波型 | ✅ |
| Git Tag `v2.0-fifo-async-gray` 已推送 | ✅ |

可結案，進入下一個設計。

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