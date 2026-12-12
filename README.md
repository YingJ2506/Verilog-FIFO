# Async FIFO — 非同步雙時脈 Gray-code FIFO + 驗證環境

**SystemVerilog · 參數化 · Gray-code 指標 · 雙級同步器 · 雙域 Reset Synchronizer · SVA 斷言 · Python 離線分析**  
**環境**：EDA Playground (Icarus Verilog + EPWave) / Verilator (本地 CI)  
**狀態**：v2.0 非同步 FIFO 完成 · 目標：Scoreboard、Functional Coverage、SVA 強化、SV Interface  
**結構**：`rtl/` `tb/` `py/` `sim/` `docs/` `local_ref/` — 專案自包含

---

## 專案概覽

**目標**：實作參數化非同步 FIFO (雙時脈、Gray-code pointer)，包含雙級指標同步器、各域獨立 reset synchronizer、CDC-safe full/empty 判斷，並以導向測試、隨機測試、SVA 斷言、Python 離線分析完成功能驗證。

**模組架構**：
- `afifo_rtl.sv`：非同步 FIFO，參數化 `WIDTH`、`DEPTH` (2 的冂次、≥4)；`ADDR_BITS=$clog2(DEPTH)`、`PTR_BITS=ADDR_BITS+1`；Binary pointer 本地索引/遞增、Gray pointer 跨域同步；雙級同步器 (`*_f1`, `*_f2`)；`full_next`/`empty_next` 每拍更新；`overflow`/`underflow` 單週期脈衝；`dout_r` + `assign dout` 無毛刺輸出；DEPTH 合法性檢查 (`$fatal`)；指標邊界 SVA 斷言
- `afifo_tb.sv`：雙時脈 TB (100MHz/71.43MHz)；導向測試 (reset、基本讀寫、overflow、underflow、pointer wrap、stress)；`reset_wt_domain`/`reset_rd_domain`/`reset_afifo` 分域 reset task；`random_test`、`concurrent test`、`reset-in-process` 預留啟用；Gray code/sync 狀態觀測 display；邊緣計數 overflow/underflow；指標地址斷言
- `py/fifo_verify.py`：離線 Log 解析器 (待更新支援雙時脈格式)
- `py/verification.py`：輔助驗證工具 (待更新)

**關鍵參數**：`WIDTH=8`、`DEPTH=16`、`ADDR_BITS=4`、`PTR_BITS=5`，皆可覆寫

**驗證策略**：
- 導向測試：Reset (雙域/單域)、Idle、連續寫入至滿、連續讀取至空、同時讀寫、寫滿後再寫 (overflow)、讀空後再讀 (underflow)、操作中 Reset、Pointer wrap
- 隨機模式：約束 `wt_en` / `rd_en`，雙時脈獨立隨機，10k+ 週期
- 斷言：指標地址範圍、DEPTH 合法性、`overflow`/`underflow` 脈衝寬度 = 1、Gray code 單 bit 變化 (規劃中)
- Python Log 分析：模擬器斷言關閉或僅留 Log 時的第二道防線

**環境**：EDA Playground (Icarus Verilog + EPWave)，Verilator 本地/CI (`--coverage` 產生 line/toggle coverage)

---

## 技術亮點

| 能力 | 實作方式 |
|------|----------|
| **非同步雙時脈** | `wt_clk` / `rd_clk` 獨立時脈域，無相位關係假設 |
| **Gray-code 指標** | Binary 本地遞增 + `gray = bin ^ (bin >> 1)`；跨域僅傳 Gray code |
| **雙級同步器** | `rgray → rgray_f1 → rgray_f2` (到寫域)；`wgray → wgray_f1 → wgray_f2` (到讀域) |
| **CDC-safe Full/Empty** | `full_next = (wgray_next == {~rgray_sync[MSB:MSB-1], rgray_sync[MSB-2:0]})`；`empty_next = (rgray_next == wgray_sync)` |
| **雙域 Reset Synchronizer** | 各域獨立 2-FF reset sync (`wt_rst_sync_n`/`rd_rst_sync_n`)，async assert / sync deassert |
| **全參數化 RTL** | `WIDTH`、`DEPTH`、`ADDR_BITS`、`PTR_BITS` 參數化；`localparam` 編譯期自動計算 |
| **單週期脈衝輸出** | `overflow`/`underflow` 僅在違規發生那一拍拉高；`pre_` 邊緣偵測精確計數 |
| **輸出暫存器 + Assign** | `dout_r` + `assign dout = dout_r` — 無毛刺、形式化可觀察、registered output 1-cycle latency |
| **SVA 斷言** | 指標地址 `< DEPTH`、DEPTH 必為 2 的冂次且 ≥4 (`$fatal`)、脈衝寬度 (規劃中) |
| **雙域 Reset Task** | `reset_wt_domain`、`reset_rd_domain`、`reset_afifo` — 可獨立/聯合測試 reset 協定 |
| **Gray/Sync 觀測** | TB display 即時顯示 `wgray`/`rgray`/`*_sync`，利於 CDC 除錯 |
| **Python 離線分析** | 解析 log，逐週期比對 full/empty 與 write/read，標出違規 (待更新格式) |

---

## 關鍵設計決策

### Binary vs Gray Pointer
保留本地 binary pointer (`wbin`/`rbin`)：低位索引 memory、完整 pointer 含 wrap bit 遞增。Gray pointer (`wgray`/`rgray`) 僅用於跨域同步。不可用 Gray code 當 memory address。

### Full/Empty 判斷
- **Full**：下一個 write Gray pointer == 同步過來的 read Gray pointer **最高兩位反轉** (標準 power-of-2 FIFO 公式)
- **Empty**：下一個 read Gray pointer == 同步過來的 write Gray pointer
- **每拍更新**：`full`/`empty` 每個本地 clock edge 都重算，因為同步器傳來的對側 pointer 可能在本地無交易時改變

### Reset Policy
- 外部 reset：`wt_rst_n`、`rd_rst_n` (active-low)
- 各域內部 2-FF reset synchronizer：async assert、sync deassert
- 下游 sequential block sensitivity list 必須用同步後 reset (`wt_rst_sync_n`/`rd_rst_sync_n`)
- 兩域必須共同進入 reset 以確保 pointer/同步器歸零；單域 reset 需額外 flush 協定 (未實作)

### Pointer Wrap
`PTR_BITS = ADDR_BITS + 1`：DEPTH=16 → 5 bits (0~31)。`wbin[3:0]` 為 address，`wbin[4]` 為 wrap bit。寫滿 16 筆後 `wbin` 15→16 (wrap bit 翻轉)，Gray code 15(8)→16(24) 單 bit 變化。

---

## 驗證收斂

| 檢查項目 | 方法 | 結果 |
|----------|------|------|
| 功能正確性（導向） | Reset、Idle、寫滿、讀空、同時讀寫、overflow、underflow、操作中 Reset、Pointer wrap、Stress | PASS (EDA Playground Icarus + EPWave) |
| 隨機壓力 | `random_test` (10k cycles, 雙時脈獨立隨機) | 待啟用驗證 |
| 斷言 | 指標地址範圍、DEPTH 合法性、脈衝寬度 | PASS |
| 跨域同步 | Gray code 單 bit 變化、同步器 2-cycle 延遲、full/empty 正確拉升/拉低 | 波型觀察 PASS |
| Python Log 分析 | 待更新格式支援雙時脈 | 待驗證 |
| 覆蓋率 (結構) | Verilator `--coverage` line/toggle | 待跑 |
| 覆蓋率 (功能) | `covergroup` 已規劃；Icarus/Verilator 不支援，需 VCS/Questa | 待工具 |

---

## 深度文檔索引

| 文檔 | 內容 | 狀態 |
|------|------|------|
| `docs/architecture.md` | 區塊圖、Gray pointer 架構、時序參數表、CDC 考量、同步 FIFO 對照 | ⚠️ 需更新為 async 版 |
| `docs/waveform_analysis.md` | Reset / 寫入 / 讀取 / 同時讀寫 / overflow / underflow / 操作中 Reset / Pointer wrap 時序圖 | ⚠️ 需更新為 async 版 |
| `docs/design_decisions.md` | 設計決策 (DD-FIFO-001~009 同步版 + 非同步新增決策) | ⚠️ 需更新 |
| `docs/debug_log.md` | 除錯記錄 (含非同步版 CDC 除錯) | ⚠️ 需更新 |
| `CHANGELOG.md` | v1.0 → v2.0-fifo-sync → v2.0-fifo-async-gray 完整變更對照 | ✅ 已同步 |
| `WORKLOG.md` | 逐日思考 / 決策 / AI 互動軌跡 | ✅ 最新 |
| `local_ref/async_fifo_gray_pointer_learning_2026-12-09.md` | 非同步 FIFO Gray pointer 學習詳細紀錄 | ✅ 完成 |

---

## 路線圖 (v2.1+ 目標)

| Task | 聚焦 | 技術挑戰 |
|------|------|----------|
| **F-02** | 全參數化增強 | 非 2 冂次 `DEPTH` 的 Gray code 繞回、`ASYNC=0/1` 模式切換、`initial` 參數驗證 |
| **F-03** | SVA 斷言強化 | Gray transition 單 bit 變化、資料完整性、脈衝協議、Reset 行為、CDC 屬性 |
| **F-04** | Functional Coverage | `state × op` cross、overflow/underflow bins、pointer wrap、CDC sync delay — 需 VCS/Questa |
| **F-05** | SV Rewrite + Interface | `interface afifo_if`、`modport`、`logic` 型別、packed struct、移除 `reg`/`wire` 混用 |
| **F-06** | 隨機強化 + 回歸 | 加權隨機 (邊界偏壓)、seed 參數化、多 seed Python 回歸腳本、Scoreboard 自動比對 |
| **F-07** | 形式化驗證規劃 | 假設 / 性質 / 工具設定 (Jasper)，或無工具時的書面規劃 |
| **F-08** | 文檔完善 | README、波型截圖、Release Notes、架構文檔同步 |

---

## 快速開始 (EDA Playground)

- **專案儲存頁面**：`https://www.edaplayground.com/x/Fxqt`  
  開啟後可直接查看此專案在 EDA Playground 上的 RTL 與 TB 檔案，供後續繼續驗證或展示使用。

```bash
# 1. 複製 rtl/afifo_rtl.sv + tb/afifo_tb.sv 到 EDA Playground
# 2. 選擇：Icarus Verilog + EPWave
# 3. 編譯參數加 -assert svaext -g2012
# 4. Run → Console 顯示 PASS/FAIL、EPWave 觀察波型
```

```systemverilog
// 核心斷言 (afifo_rtl.sv)
assert_wr_ptr: assert property (@(posedge wt_clk) disable iff (!wt_rst_sync_n) wbin[ADDR_BITS-1:0] < DEPTH);
assert_rd_ptr: assert property (@(posedge rd_clk) disable iff (!rd_rst_sync_n) rbin[ADDR_BITS-1:0] < DEPTH);
// DEPTH guard (elaborate-time)
if ((DEPTH < 4) || ((DEPTH & (DEPTH - 1)) != 0)) $fatal(1, "DEPTH must be power of 2 and >=4");
```

```bash
# Python 離線分析 (模擬結束後，待更新格式)
python py/fifo_verify.py local_ref/fifo_log1.txt
```

---

## 本地 Verilator 驗證 (CI/回歸)

```bash
# 安裝 Verilator (v5.044+)
# Ubuntu: apt install verilator
# macOS: brew install verilator

# 編譯 + 執行 + Coverage
verilator --cc --exe --build --trace -j 0 \
  -CFLAGS "-std=c++17 -O2" \
  --coverage \
  rtl/afifo_rtl.sv tb/afifo_tb.sv \
  --top-module afifo_tb

# 執行
./obj_dir/Vafifo_tb

# 產生覆蓋率報告
verilator_coverage --annotate annotated/ coverage.dat
```

---

## 倉庫結構

```
.
├── rtl/
│   └── afifo_rtl.sv           # 非同步 Gray-code FIFO、斷言
├── tb/
│   └── afifo_tb.sv            # 雙時脈 TB、導向/隨機測試、觀測、斷言
├── py/
│   ├── fifo_verify.py         # Log 解析 (待更新雙時脈格式)
│   └── verification.py        # 輔助工具 (待更新)
├── sim/
│   ├── scripts/eda_playground_template.txt
│   ├── waveforms/             # PNG 截圖 (待補)
│   └── reference/             # 精選規格/片段
├── docs/
│   ├── architecture.md        # ⚠️ 需更新
│   ├── waveform_analysis.md   # ⚠️ 需更新
│   ├── design_decisions.md    # ⚠️ 需更新
│   └── debug_log.md           # ⚠️ 需更新
├── local_ref/                 # 私有：PPT、Log、舊版本 (gitignored)
├── .gitignore
├── CHANGELOG.md
├── WORKLOG.md
└── README.md
```

---

> **Repository**：`https://github.com/YingJ2506/Verilog-FIFO`  
> **Tag**：`v2.0-fifo-sync` (同步基線) → `v2.0-fifo-async-gray` (非同步基線，**已釋出**)  
> **Next Tag**：`v2.1-fifo-async-verified` (Scoreboard + Coverage + SVA 強化)