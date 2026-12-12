# Design Decisions Log - FIFO Project

> **⚠️ 版本提示**：本文檔記錄 **同步 FIFO v2.0 (v2.0-fifo-sync)** 設計決策 (DD-FIFO-001~009)。非同步 Gray-code FIFO (v2.0-fifo-async-gray) 新增決策 (CDC、Gray code、雙域 reset、非 2 冂次 DEPTH 等) 待補充。

## Decision Index

| ID | Topic | Status | Date |
|----|-------|--------|------|
| DD-FIFO-001 | FSM State Encoding: 4-State Enum | ✅ Done | 2025-08 |
| DD-FIFO-002 | Count Register Width: `LOG_WIDTH+1` | ✅ Done | 2025-07 |
| DD-FIFO-003 | Pointer Update: Pre-Judge Then Act | ✅ Done | 2025-08 |
| DD-FIFO-004 | Overflow/Underflow: Pulse (Not Level) | ✅ Done | 2025-08 |
| DD-FIFO-005 | Output Register + Assign Separation | ✅ Done | 2025-07 |
| DD-FIFO-006 | TB Dual-Mode: `MODE` Parameter | ✅ Done | 2025-08 |
| DD-FIFO-007 | Python Log Analysis as Safety Net | ✅ Done | 2025-09 |
| DD-FIFO-008 | Covergroup Written (Tool-Gated) | ✅ Done | 2025-08 |
| DD-FIFO-009 | Async Migration: Gray Code + Dual-Flop | 📋 Planned | F-01 |

---

## DD-FIFO-001: FSM State Encoding — 4-State Enum

### Background
v1.0~v1.1 used combinational `if-else` on `{wt_en, rd_en}` directly in `always_ff`. v1.2 introduced explicit FSM.

### Options
| Option | Encoding | Pros | Cons |
|--------|----------|------|------|
| A: 2-bit combinational | `{wt_en, rd_en}` → direct | Simple, no state reg | No state history, hard to extend, lint warns |
| B: 2-bit enum (4 states) | `IDLE/READ/WRITE/WRITE_READ` | Explicit, `case` no latch, coverage-ready | 1 extra state reg |
| C: One-hot (4 bits) | `4'b0001/0010/0100/1000` | Formal-friendly, easy debug | More bits, overkill for 4 states |

### Decision: **Option B (2-bit enum)**
```systemverilog
typedef enum logic [1:0] {
    IDLE         = 2'b00,
    READ_ONLY    = 2'b01,
    WRITE_ONLY   = 2'b10,
    WRITE_READ   = 2'b11
} state_t;
```

### Rationale
- **No latch**: `always_comb` + `case` forces full assignment
- **Coverage**: Each state = 1 bin, transitions = explicit arcs
- **Extensible**: Add `FLUSH`, `PAUSE` states without recoding
- **Synthesis**: 2-bit enum → optimal encoding auto-selected
- **Debug**: Waveform shows `state_t` names, not raw bits

### Impact
- All FSM logic in `always_comb` (next-state) + `always_ff` (state-reg)
- TB covergroup bins map 1:1 to enum values

---

## DD-FIFO-002: Count Register Width — `LOG_WIDTH+1` Bits

### Background
v1.0 used `logic [3:0] ct` for DEPTH=16. `ct==16` wrapped to 0 → `full` stuck high.

### Options
| Option | Width | Range | Issue |
|--------|-------|-------|-------|
| A: `LOG_WIDTH` | 4 | 0..15 | Misses `DEPTH` (16) |
| B: `LOG_WIDTH+1` | 5 | 0..16 | Covers 0..DEPTH exactly |
| C: Fixed 8 bits | 8 | 0..255 | Waste, not parameterized |

### Decision: **Option B (`LOG_WIDTH+1`)**
```systemverilog
parameter int LOG_WIDTH = $clog2(DEPTH);  // 4 for DEPTH=16
logic [LOG_WIDTH:0] ct;  // 5 bits: 0..16
```

### Rationale
- `ct` range: 0 (empty) to DEPTH (full) inclusive = `DEPTH+1` values
- `LOG_WIDTH = $clog2(DEPTH)` gives bits for 0..DEPTH-1
- `+1` bit covers the `DEPTH` value
- Auto-scales: DEPTH=1000 → `LOG_WIDTH=10` → `ct[10:0]` (0..1000)

### Impact
- `full  = (ct == DEPTH)`
- `empty = (ct == 0)`
- Pointer delta check: `ct == (wt_p - rd_p + DEPTH) % DEPTH`

---

## DD-FIFO-003: Pointer Update — Pre-Judge Then Act

### Background
v1.0~v1.2: "Act then judge" — update pointers/ct first, then compute `full/empty` from new values. Caused 1-cycle lag in status flags.

### Options
| Approach | Timing | Full/Empty Latency |
|----------|--------|-------------------|
| Act then Judge | Update → Check | 1 cycle lag |
| Pre-Judge Then Act | Check → Update | 0 cycle lag (same cycle) |

### Decision: **Pre-Judge Then Act**
```systemverilog
// Compute next full/empty from CURRENT ct (before update)
logic next_full  = (ct == DEPTH);
logic next_empty = (ct == 0);

unique case (next_state)
    WRITE_ONLY: begin
        if (!next_full) begin  // Check BEFORE write
            memory[wt_p] <= din;
            wt_p <= wt_p + 1;
            ct <= ct + 1;
        end else overflow <= 1'b1;
    end
    // ...
endcase
```

### Rationale
- **Zero-latency status**: `full`/`empty` reflect true state at cycle boundary
- **Overflow/underflow precise**: Check `next_full` before write attempt
- **Simpler assertions**: `full == (ct==DEPTH)` holds at all times
- **Formal-friendly**: No temporal lag between action and status

### Impact
- All pointer/CT updates in same `always_ff` block as state update
- `overflow`/`underflow` pulse generated in same cycle as violation attempt

---

## DD-FIFO-004: Overflow/Underflow — Pulse (1-Cycle) Not Level

### Background
v1.3 used level signals: `overflow` stayed high while `wt_en=1 && full=1`. TB counter overcounted.

### Options
| Signal Type | TB Counting | Waveform Clarity |
|-------------|-------------|------------------|
| Level | Overcounts (1 per cycle held) | Hard to see event boundaries |
| Pulse (1-cycle) | Exact (1 per event) | Clear event markers |

### Decision: **Pulse + Edge Detection for Counting**
```systemverilog
// RTL: 1-cycle pulse
overflow <= 1'b1;  // Only in violation cycle
// Next cycle automatically cleared in always_ff default

// TB: Edge detection for exact counting
logic pre_overflow;
always_ff @(posedge clk) pre_overflow <= overflow;
wire overflow_event = overflow & ~pre_overflow;
if (overflow_event) overflow_count++;
```

### Rationale
- **Waveform**: Single-cycle spike = unmistakable event
- **TB counting**: `overflow_event` = rising edge = exactly 1 per violation
- **Assertion**: `$rose(overflow) |-> ##1 !overflow` verifies pulse width
- **No sticky state**: Automatically clears next cycle

### Impact
- TB `overflow_count`/`underflow_count` exact
- Assertions verify pulse protocol
- Waveform: clear event markers at violation instants

---

## DD-FIFO-005: Output Register + Assign Separation

### Background
v1.0: `dout` assigned directly in `always_ff`. v1.1 introduced `dout_r` + `assign`.

### Options
| Pattern | Glitch Risk | Formal | Maintainability |
|---------|-------------|--------|-----------------|
| Direct in `always_ff` | Medium (combinational path) | Harder | Mixed logic |
| `reg` + `assign` | Zero (registered output) | Native | Separated |

### Decision: **Output Register + Assign**
```systemverilog
logic [DATA_WIDTH-1:0] dout_r;
always_ff @(posedge clk) begin
    if (rd_en && !empty) dout_r <= memory[rd_p];
end
assign dout = dout_r;
```

### Rationale
- **Glitch-free**: Output only changes at clock edge
- **Formal**: `dout_r` directly observable, `assign` is transparent
- **Separation**: Combinational output logic isolated from sequential
- **Extendable**: Add parity/ECC on `dout_r` without touching memory logic

### Impact
- All outputs (`dout`, `full`, `empty`, `overflow`, `underflow`) use this pattern
- Consistent across project

---

## DD-FIFO-006: TB Dual-Mode — `MODE` Parameter

### Background
v1.0~v1.2: Separate TBs for directed vs random. v1.3 unified with `MODE`.

### Options
| Approach | Code Duplication | Switching | Maintenance |
|----------|------------------|-----------|-------------|
| Separate TBs | High | Manual | Diverge over time |
| Single TB + `MODE` | Zero | Parameter | Single source |

### Decision: **Single TB with `MODE` Parameter**
```systemverilog
parameter MODE = 0;  // 0=directed, 1=random

generate
    if (MODE == 0) begin : directed_tests
        // Fixed sequence
    end else begin : random_tests
        // Constrained random
    end
endgenerate
```

### Rationale
- **Zero duplication**: Same checkers, assertions, coverage for both modes
- **CI-friendly**: `MODE` passed as `+define+MODE=1` in regression
- **Coverage**: Same `covergroup` collects for both (when tool supports)
- **No divergence**: Bug fix in directed path auto-applies to random

### Impact
- `MODE=0`: Fast regression smoke test
- `MODE=1`: Overnight random stress
- Same binary, same coverage DB (when tool supports)

---

## DD-FIFO-007: Python Log Analysis — Offline Safety Net

### Background
Simulator assertions can be disabled (`-assert off`), log-only runs miss violations.

### Decision: **Python Post-Sim Parser**
```python
# fifo_verify.py
def analyze_log(log_file):
    for line in log_file:
        parse: time, clk, rst_n, wt_en, rd_en, full, empty, ct, overflow, underflow
        check: if wt_en and full -> violation
               if rd_en and empty -> violation
               if ct > DEPTH or ct < 0 -> violation
               if overflow not pulse -> violation
    report: violations, counts, timestamps
```

### Rationale
- **Tool-independent**: Runs on any log, any simulator
- **CI gate**: Can fail build if violations found in logs
- **Debug**: Timestamps pinpoint exact cycle
- **Regression**: Batch-process 100+ log files overnight

### Impact
- Not a replacement for assertions — complementary
- Catches "assertions disabled" and "log-only" scenarios
- Documents expected protocol in executable form

---

## DD-FIFO-008: Covergroup Written (Tool-Gated)

### Background
Icarus Verilog (EDA Playground) doesn't support `covergroup`.

### Decision: **Write Covergroup Anyway, Document Tool Requirement**
```systemverilog
covergroup fifo_cg @(posedge clk);
    state_cp:      coverpoint state { bins idle=IDLE, bins rd=READ_ONLY, ... }
    op_cp:         coverpoint {wt_en, rd_en} { bins wr=2'b10, bins rd=2'b01, ... }
    state_x_op:    cross state_cp, op_cp;
    ovf_cp:        coverpoint overflow { bins pulse=1, bins no_pulse=0; }
    udf_cp:        coverpoint underflow { bins pulse=1, bins no_pulse=0; }
endgroup
```

### Rationale
- **Investment protection**: Code ready when VCS/Questa available
- **Documentation**: Shows verification intent
- **No cost**: Ignored by Icarus, no sim impact
- **Portable**: Standard SystemVerilog

### Impact
- `covergroup` instance in TB, sampled `@(posedge clk)`
- Runs silently on Icarus, collects on VCS/Questa
- Documented in README: "requires VCS/Questa"

---

## DD-FIFO-009: Async Migration — Gray Code + Dual-Flop (Planned F-01)

### Background
Sync FIFO complete. Next: async dual-clock with CDC-safe pointers.

### Planned Architecture
```
wr_clk domain:          rd_clk domain:
  wr_ptr_bin ──────▶    sync_rd_ptr_gray (2-flop)
  wr_ptr_gray ──────▶    (gray encoded)
                          |
                          ▼
  sync_wr_ptr_gray ◀───── rd_ptr_gray
  (2-flop)                (gray encoded)
```

### Key Decisions (Pre-Commit)
| Decision | Choice | Rationale |
|----------|--------|-----------|
| Pointer Encoding | Gray code | 1-bit change/cycle → safe CDC |
| Synchronizer | Dual-flop (`reg [1:0]`) | MTBF adequate for typical frequencies |
| Full/Empty | Async comparison of Gray pointers | No combinational CDC path |
| Data Memory | Shared, dual-port or muxed | Same physical memory |

### Open Questions
- `DEPTH` non-power-of-2 → Gray code wrap handling
- `wr_clk`/`rd_clk` frequency ratio constraints
- Formal CDC verification (Jasper) availability

---

## Related Documents
- `architecture.md` — FSM, async expansion diagram
- `waveform_analysis.md` — Waveforms showing decisions in action
- `debug_log.md` — Anomalies that drove decisions
- `../CHANGELOG.md` — Version history
- `../WORKLOG.md` — Daily trace