# Async FIFO — 非同步雙時脈 Gray-code FIFO + 驗證環境

**SystemVerilog · 參數化 · Gray-code 指標 · 雙級同步器 · 雙域 Reset Synchronizer · SVA 斷言 · Scoreboard 自動驗證**  
**狀態**：v2.0 非同步 FIFO 已完成並驗證（Tag: `v2.0-fifo-async-gray`）  
**結構**：`rtl/` `tb/` `py/` `sim/` `docs/` `local_ref/` — 專案自包含

---

## 專案概覽

**目標**：實作參數化非同步 FIFO（雙時脈、Gray-code pointer），包含雙級指標同步器、各域獨立 reset synchronizer、CDC-safe full/empty 判斷，並以導向測試、SVA 斷言、Scoreboard 自動比對完成功能驗證。

**模組架構**：
- `rtl/afifo_rtl.sv`：非同步 FIFO，參數化 `WIDTH`、`DEPTH`（2 的冪次、≥4）；`ADDR_BITS=$clog2(DEPTH)`、`PTR_BITS=ADDR_BITS+1`；Binary pointer 本地索引/遞增、Gray pointer 跨域同步；雙級同步器；`full_next`/`empty_next` 每拍更新；`overflow`/`underflow` 單週期脈衝；`dout_r` + `assign dout` 無毛刺輸出；DEPTH 合法性 `$fatal` 檢查；指標邊界 SVA 斷言
- `tb/afifo_tb.sv`：雙時脈 TB（100MHz/71.43MHz）；導向測試（reset、基本讀寫、overflow、underflow、pointer wrap、stress）；`reset_wt_domain`/`reset_rd_domain`/`reset_afifo` 分域 reset task；`afifo_scoreboard` 自動比對 PASS/FAIL；Gray code/sync 狀態觀測 display；`random_test`、`concurrent read/write`、`reset-in-process` 保留為註解，待後續啟用
- `py/fifo_verify.py`：離線 Log 解析器（同步 FIFO 格式，非同步格式待更新）

**關鍵參數**：`WIDTH=8`、`DEPTH=16`、`ADDR_BITS=4`、`PTR_BITS=5`，皆可覆寫

**驗證結果**：
- Verilator 編譯通過（7 個 `WIDTHEXPAND`/`WIDTHTRUNC` 隱性位寬對齊警告，不影響功能，先保留）
- Directed Tests 全部 PASS（reset、寫滿、讀空、overflow/underflow pulse、pointer wrap、stress）
- Scoreboard 自動比對：Total compared: 16，Errors: 0，Remaining q: 0，**RESULT: PASS**
- VCD 波型已產生，可在 EPWave/GTKWave 觀察

---

## 已驗證證據

| 項目 | 結果 | 如何查看 |
|------|------|----------|
| RTL 編譯 | ✅ 通過 | `verilator --lint-only` 零 fatal |
| 功能模擬 | ✅ PASS | Console 顯示 Test Summary 與 Scoreboard Report |
| 資料完整性 | ✅ PASS | Scoreboard 自動比對 16 筆資料，0 error |
| 波型檔案 | ✅ 已產生 | `afifo_tb.vcd`，EPWave/GTKWave 開啟 |
| 版本控制 | ✅ 已 Tag | `v2.0-fifo-async-gray` 已推送 GitHub |
| EDA Playground | ✅ 已儲存 | `https://www.edaplayground.com/x/Fxqt` |

---

## 技術亮點

| 能力 | 實作方式 |
|------|----------|
| **非同步雙時脈** | `wt_clk` / `rd_clk` 獨立時脈域 |
| **Gray-code 指標** | Binary 本地遞增 + Gray 跨域傳輸，相鄰單 bit 變化 |
| **雙級同步器** | `rgray → rgray_f1 → rgray_f2`、`wgray → wgray_f1 → wgray_f2` |
| **CDC-safe Full/Empty** | MSB-inverted Gray 比較（full），Gray 相等（empty），每拍更新 |
| **雙域 Reset** | Active-low 外部 reset → 各域 2-FF reset sync（async assert / sync deassert） |
| **全參數化** | `WIDTH`、`DEPTH`、`ADDR_BITS`、`PTR_BITS` 自動計算 |
| **單週期脈衝輸出** | `overflow`/`underflow` 僅在違規那一拍拉高 |
| **輸出暫存器 + Assign** | `dout_r` + `assign dout = dout_r`，無毛刺、1-cycle latency |
| **SVA 斷言** | 指標地址範圍 `< DEPTH`、DEPTH 合法性 `$fatal` |
| **Scoreboard 自動驗證** | 雙時脈 mailbox 比對，寫端進隊、讀端出隊比對 |

---

## 關鍵設計決策

- **Binary vs Gray**：保留本地 binary pointer（低位索引 memory、含 wrap bit），Gray pointer 僅用於跨域同步，不可當 memory address。
- **Full/Empty**：Full 用 MSB-inverted Gray 公式；Empty 用 Gray 相等。每個本地 clock edge 都重算 flag，不只在 fire 時。
- **Reset Policy**：Async assert / Sync deassert；各域獨立同步；兩域必須共同進入 reset。
- **Pointer Wrap**：`PTR_BITS = ADDR_BITS + 1`，DEPTH=16 → 5 bits，`bin[3:0]` 為 address，`bin[4]` 為 wrap bit。

---

## 路線圖（F-01 已完成）

| Task | 狀態 | 技術內容 |
|------|------|----------|
| **F-01** 非同步雙時脈 + Gray-code | ✅ 已完成 | `v2.0-fifo-async-gray` 已 Tag |
| **F-02** 全參數化增強 | ⬜ 未來可選 | 非 2 冪次 DEPTH 的 Gray 繞回、`ASYNC=0/1` 模式切換 |
| **F-03** SVA 斷言強化 | ⬜ 未來可選 | Gray transition 單 bit 變化、資料完整性、CDC 屬性 |
| **F-04** Functional Coverage | ⬜ 未來可選 | `covergroup` 已寫在 TB，需 VCS/Questa 跑報告 |
| **F-05** SV Interface 重寫 | ⬜ 未來可選 | `interface`、`modport`、`packed struct` |
| **F-06** 隨機強化 + 回歸 | ⬜ 未來可選 | 啟用 TB 註解中的 random/concurrent 測試、多 seed script |
| **F-07** 形式化驗證規劃 | ⬜ 未來可選 | 書面規劃，或無工具時不執行 |
| **F-08** 文檔完善 | ✅ 已完成 | README、CHANGELOG、WORKLOG 已同步，docs 為同步版參考 |

> 文檔不是「結案後才做」的任務，每個里程碑都會同步更新 README、CHANGELOG、WORKLOG，這次 F-01 結案時已完成。

---

## 快速開始（EDA Playground）

- **專案頁面**：`https://www.edaplayground.com/x/Fxqt`（開啟即可查看此專案 RTL 與 TB）
- 使用 Icarus Verilog + EPWave，預設編譯參數即可，不需特別加參數
- 貼上 `rtl/afifo_rtl.sv` 與 `tb/afifo_tb.sv`，Run → Console 看 PASS/FAIL、EPWave 看波型

---

## 倉庫結構

```
.
├── rtl/
│   └── afifo_rtl.sv           # 非同步 Gray-code FIFO + SVA 斷言
├── tb/
│   └── afifo_tb.sv            # 雙時脈 TB + Scoreboard 自動比對
├── py/
│   ├── fifo_verify.py         # Log 解析器（同步格式，非同步格式待更新）
│   └── verification.py        # 輔助工具
├── sim/
│   ├── scripts/eda_playground_template.txt
│   ├── waveforms/             # PNG 截圖（待補）
│   └── reference/
├── docs/
│   ├── architecture.md        # ⚠️ 同步 FIFO v2.0 版本，async 版見 README/WORKLOG
│   ├── waveform_analysis.md   # ⚠️ 同上
│   ├── design_decisions.md    # ⚠️ 同上
│   └── debug_log.md           # ⚠️ 同上
├── local_ref/
│   ├── async_fifo_gray_pointer_learning_2026-12-09.md
│   └── interview_prep_afifo_2026-12-12.md   # 私有：面試呈現準備，不上 Git
├── .gitignore
├── CHANGELOG.md
├── WORKLOG.md
└── README.md
```

---

> **Repository**：`https://github.com/YingJ2506/Verilog-FIFO`  
> **Tag**：`v2.0-fifo-sync`（同步基線）→ `v2.0-fifo-async-gray`（非同步基線，**已釋出**）