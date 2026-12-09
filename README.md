# FIFO — 同步 FIFO + Python 驗證

**SystemVerilog · 參數化 · 斷言驗證 · FSM (case) · 隨機 TB · Python Log 分析**  
**環境**：EDA Playground (Icarus Verilog + EPWave)  
**狀態**：v2.0 同步 FIFO 完成 · 目標：非同步灰碼 + 全參數化 + SVA + 覆蓋率 + SV 重寫  
**結構**：`rtl/` `tb/` `py/` `sim/` `docs/` `local_ref/` — 專案自包含

---

## 專案概覽

**目標**：實作參數化同步 FIFO，並以斷言、隨機測試、Python Log 分析完成功能驗證，作為後續非同步灰碼版本（F-01）的基線。

**模組架構**：
- `fifo_rtl.sv`：單時脈 FIFO，參數化 `DATA_WIDTH`、`DEPTH`、`LOG_WIDTH`；4 狀態 FSM（IDLE / READ_ONLY / WRITE_ONLY / WRITE_READ）；`dout_r` 暫存輸出 + `assign dout`；overflow / underflow 為單週期脈衝；內建邊界與協議斷言
- `fifo_tb.sv`：雙模式 TB，`MODE=0` 導向測試、`MODE=1` 約束隨機；`covergroup` 收集 state × operation cross；overflow / underflow 以邊緣偵測精確計數
- `py/fifo_verify.py`：離線 Log 解析器，逐週期檢查 `write while full`、`read while empty`、`ct` 越界，輸出違規與時間戳
- `py/verification.py`：輔助驗證工具

**關鍵參數**：`DATA_WIDTH=8`、`DEPTH=16`、`LOG_WIDTH=$clog2(DEPTH)`，皆可覆寫

**驗證策略**：
- 導向測試：Reset、Idle、連續寫入至滿、連續讀取至空、同時讀寫、寫滿後再寫、讀空後再讀、操作中 Reset
- 隨機模式：約束 `wt_en` / `rd_en` / `rst_n`，10k+ 週期，斷言全程開啟
- 斷言：`full` ↔ `ct==DEPTH`、`empty` ↔ `ct==0`、指標邊界、`ct` 與指標差值一致、脈衝寬度 = 1 週期
- Python Log 分析：模擬器斷言關閉或僅留 Log 時的第二道防線

**環境**：EDA Playground (Icarus Verilog + EPWave)，無本地模擬器

---

## 技術亮點

| 能力 | 實作方式 |
|------|----------|
| **全參數化 RTL** | `DATA_WIDTH`、`DEPTH`、`LOG_WIDTH` 參數化；`localparam` 於編譯期自動計算位寬 |
| **單週期脈衝輸出** | `overflow` / `underflow` 僅在違規發生的那一拍拉高，事件邊界清楚 |
| **FSM with Case** | 4 狀態 enum（`IDLE`、`READ_ONLY`、`WRITE_ONLY`、`WRITE_READ`）；`always_comb` next-state + `always_ff` state-reg，零 Latch |
| **輸出暫存器 + Assign** | `logic dout_r; assign dout = dout_r;` — 無毛刺、形式化可觀察 |
| **斷言套件** | `full` ↔ `ct==DEPTH`、`empty` ↔ `ct==0`、指標邊界、`overflow`/`underflow` 脈衝寬度 = 1 |
| **雙模式 TB** | `MODE` 參數切換導向 ↔ 隨機，同一份 TB、零重複 |
| **Covergroup（已撰寫，工具受限）** | `state × operation` cross、`overflow`/`underflow` bins — Icarus 不支援，需 VCS/Questa |
| **Python Log 分析** | 解析 `fifo_log*.txt`，逐週期比對 `full`/`empty` 與 `write`/`read`，標出違規週期 |

---

## 關鍵設計決策

### FSM 編碼：4 狀態 Enum
以 `typedef enum logic [1:0] {IDLE, READ_ONLY, WRITE_ONLY, WRITE_READ}` 明確覆蓋四種讀寫組合。`always_comb` + `unique case` 保證完整賦值、無 Latch；每個狀態對應一個覆蓋率 bin，狀態轉移即轉移弧。

### 計數位寬：`LOG_WIDTH+1` bits
`ct` 需表示 0..DEPTH（含 DEPTH），DEPTH=16 共 17 個值，需 5 bits。v1.0 使用 `logic [3:0] ct`，16 溢位回 0，導致 `full` 永遠拉高；改為 `logic [LOG_WIDTH:0] ct` 後修正，且隨 `DEPTH` 自動縮放。

### 指標更新：先判斷後動作
先以當前 `ct` 算出 `next_full` / `next_empty`，再決定是否更新指標與計數。狀態旗標與動作同拍生效，避免「先動作後判斷」造成 `full`/`empty` 落後一拍。

### Overflow / Underflow：脈衝而非位準
位準訊號在 `wt_en && full` 持續期間維持高檔，TB 會重複計數。改為單週期脈衝後，搭配 `pre_overflow` 邊緣偵測，事件計數精確，波型上也一目了然。

### Python Log 分析：離線安全網
解析器獨立於模擬器，重跑 `full`/`empty` 與 `write`/`read` 的逐週期關係。即使斷言被關閉、或只有 Log 的環境，仍能抓出協議違規，適合放進 CI 作為 gate。

---

## 驗證收斂

| 檢查項目 | 方法 | 結果 |
|----------|------|------|
| 功能正確性（導向） | Reset、Idle、寫滿、讀空、同時讀寫、overflow、underflow、操作中 Reset | PASS（v1.0 → v2.0） |
| 隨機壓力 | `MODE=1`，10k 週期，約束 `wt_en`/`rd_en`/`rst_n` | PASS |
| 斷言 | `full`/`empty` 一致性、指標邊界、`ct` 追蹤、脈衝寬度 | PASS（EDA Playground，`-assert svaext`） |
| Python Log 分析 | `fifo_log1.txt` + `fifo_verify.py` → 0 違規 | PASS |
| 覆蓋率 | Covergroup 已撰寫；Icarus 不支援，需 VCS/Questa | 待工具 |

---

## 深度文檔索引

| 文檔 | 內容 |
|------|------|
| `docs/architecture.md` | 區塊圖、FSM 狀態圖、時序參數表、非同步擴充架構 |
| `docs/waveform_analysis.md` | Reset / 寫入 / 讀取 / 同時讀寫 / overflow / underflow / 操作中 Reset 時序圖 |
| `docs/design_decisions.md` | 9 大決策權衡（DD-FIFO-001 ~ 009）：FSM 編碼、計數位寬、指標策略、脈衝輸出、Python 安全網等 |
| `docs/debug_log.md` | 6 筆除錯完整記錄：計數溢位、`ct` 震盪、輸出毛刺、TB 重複計數、FSM Latch、覆蓋率工具缺口 |
| `CHANGELOG.md` | v1.0 → v2.0 完整變更對照（Keep a Changelog） |
| `WORKLOG.md` | 逐日思考 / 決策 / AI 互動軌跡 |

---

## 路線圖（v2.0 目標：`v2.0-fifo-async-gray`）

| Task | 聚焦 | 技術挑戰 |
|------|------|----------|
| **F-01** | 非同步雙時脈 + 灰碼 | `wr_clk` / `rd_clk` 雙域、Gray 編碼、雙級同步器、CDC-safe full/empty |
| **F-02** | 全參數化 | 非 2 次方 `DEPTH` 的灰碼繞回、`ASYNC=0/1` 模式切換、`initial` 參數驗證 |
| **F-03** | SVA 斷言強化 | 指標單調性、資料完整性、脈衝協議、Reset 行為 |
| **F-04** | 功能覆蓋率 | `state × op` cross、overflow/underflow bins、狀態轉移覆蓋 |
| **F-05** | SV 重寫 + Interface | `interface fifo_if`、`modport`、`logic` 型別、packed struct、移除 `reg`/`wire` 混用 |
| **F-06** | 隨機強化 + 回歸 | 加權隨機（邊界偏壓）、seed 參數化、多 seed Python 回歸腳本 |
| **F-07** | 形式化驗證規劃 | 假設 / 性質 / 工具設定（Jasper），或無工具時的書面規劃 |
| **F-08** | v2.0 釋出 | `git tag v2.0-fifo-async-gray`、README 完成、波型齊備、Release Notes |

---

## 快速開始（EDA Playground）

```bash
# 1. 複製 rtl/fifo_rtl.sv + tb/fifo_tb.sv 到 EDA Playground
# 2. 選擇：Icarus Verilog + EPWave
# 3. TB 設定 MODE=0（導向）或 MODE=1（隨機）
# 4. 編譯參數加 -assert svaext -g2012
# 5. Run → Console 顯示 PASS/FAIL、EPWave 觀察波型
```

```systemverilog
// TB 參數（fifo_tb.sv）
parameter MODE = 0;  // 0=導向, 1=隨機

// 核心斷言（fifo_rtl.sv）
assert_full:      assert property (@(posedge clk) disable iff (!rst_n) full  == (ct == DEPTH));
assert_empty:     assert property (@(posedge clk) disable iff (!rst_n) empty == (ct == 0));
assert_ovf_pulse: assert property (@(posedge clk) disable iff (!rst_n) $rose(overflow)  |-> ##1 !overflow);
```

```bash
# Python 離線分析（模擬結束後）
python py/fifo_verify.py local_ref/fifo_log1.txt
```

---

## 倉庫結構

```
.
├── rtl/
│   └── fifo_rtl.sv           # 參數化同步 FIFO、FSM、斷言
├── tb/
│   └── fifo_tb.sv            # 雙模式 TB、covergroup、脈衝計數
├── py/
│   ├── fifo_verify.py        # Log 解析：overflow/underflow 偵測
│   └── verification.py       # 輔助工具
├── sim/
│   ├── scripts/eda_playground_template.txt
│   ├── waveforms/            # PNG 截圖（待補）
│   └── reference/            # 精選規格/片段
├── docs/
│   ├── architecture.md
│   ├── waveform_analysis.md
│   ├── design_decisions.md
│   └── debug_log.md
├── local_ref/                # 私有：PPT、Log、舊版本（gitignored）
├── .gitignore
├── CHANGELOG.md
├── WORKLOG.md
└── README.md
```

---

> **Repository**：`https://github.com/YingJ2506/Verilog-FIFO`  
> **Tag**：`v2.0-fifo-sync`（基線）→ `v2.0-fifo-async-gray`（目標）
