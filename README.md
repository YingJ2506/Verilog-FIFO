# FIFO — Sync FIFO + Python Verification

**SystemVerilog · Parameterized · Assertion-based · FSM (case) · Random TB · Python Log Analysis**  
**Environment**: EDA Playground (Icarus Verilog + EPWave)  
**Status**: v2.0 Sync FIFO complete · Target: Async Gray-code + Full Param + SVA + Coverage + SV Rewrite  
**Structure**: `rtl/` `tb/` `py/` `sim/` `docs/` `local_ref/` — self-contained project

---

## Project Overview

**Goal**: Implement a parameterized synchronous FIFO with robust verification (assertions, random testing, Python log analysis), serving as baseline for async Gray-code migration.

**Module Architecture**:
- `fifo_rtl.sv` — Single-clock FIFO, parameterized `DATA_WIDTH`, `DEPTH`, `LOG_WIDTH`; FSM with 4 states (IDLE/READ/WRITE/WRITE_READ); center-aligned output via `assign dout = dout_r`; overflow/underflow pulse signals; assertions for bounds & protocol
- `fifo_tb.sv` — Dual-mode TB: `MODE=0` directed tests, `MODE=1` constrained random; `covergroup` for state×operation cross; overflow/underflow counting with edge detection
- `py/fifo_verify.py` — Post-sim log parser: reads `fifo_log*.txt`, detects overflow/underflow per cycle, reports violations
- `py/verification.py` — Additional verification utilities

**Key Parameters**: `DATA_WIDTH=8`, `DEPTH=16`, `LOG_WIDTH=$clog2(DEPTH)` — all overridable

**Verification Strategy**:
- Directed tests: reset, idle, write, read, simultaneous write/read, overflow, underflow, reset-during-active
- Random mode: constrained `wt_en`/`rd_en`/`rst_n`, 10k+ cycles, coverage-driven
- Assertions: `full/empty` consistency, pointer bounds, `ct` matches pointer delta, no latch
- Python log analysis: offline check for overflow/underflow missed by simulator

**Environment**: EDA Playground (Icarus Verilog + EPWave), no local simulator

---

## Technical Highlights

| Capability | Implementation |
|------------|----------------|
| **Fully Parameterized** | `DATA_WIDTH`, `DEPTH`, `LOG_WIDTH` (auto-computed); `localparam` validation |
| **Single-Cycle Pulse Outputs** | `overflow`/`underflow` asserted for exactly 1 cycle at violation instant |
| **FSM with Case** | 4-state enum (`IDLE`, `READ_ONLY`, `WRITE_ONLY`, `WRITE_READ`); `always_comb` next-state + `always_ff` state-reg |
| **Output Register + Assign** | `logic dout_r; assign dout = dout_r;` — glitch-free, formal-observable |
| **Assertion Suite** | `full`↔`ct==DEPTH`, `empty`↔`ct==0`, pointer bounds, `overflow`/`underflow` pulse width=1 |
| **Dual-Mode TB** | `MODE` parameter switches directed ↔ random; same TB, zero duplication |
| **Covergroup (Planned)** | `state × operation` cross, `overflow`/`underflow` bins — requires VCS/Questa (Icarus unsupported) |
| **Python Log Analysis** | Parses `fifo_log*.txt`, checks per-cycle `full`/`empty` vs `write`/`read` for violations |

---

## Key Design Decisions

### FSM Encoding: 4-State Enum vs 2-Bit Combinational
**Chosen**: `typedef enum logic [1:0] {IDLE, READ_ONLY, WRITE_ONLY, WRITE_READ}`  
**Why**: Explicit state names, synthesis-friendly, `case` in `always_comb` guarantees no latch, coverage bins map 1:1

### Count Register Width: `LOG_WIDTH+1` bits
**Chosen**: `logic [LOG_WIDTH:0] ct` (e.g., 5 bits for DEPTH=16)  
**Why**: `ct` ranges 0..DEPTH inclusive (16 needs 5 bits); v1.0 used 4 bits → `ct==16` wrapped to 0 → `full` stuck high

### Pointer Update: Pre-Judge Then Act
**Chosen**: Compute `next_full/next_empty` from `ct`, then update pointers in same cycle  
**Why**: Avoids "act then judge" race where `full`/`empty` lag by 1 cycle; single-cycle pulse outputs

### Overflow/Underflow as Pulse (Not Level)
**Chosen**: `overflow`/`underflow` asserted 1 cycle only at violation instant  
**Why**: Level signals cause TB counters to overcount; pulse + `pre_overflow` edge detection gives exact event count

### Python Log Analysis as Safety Net
**Chosen**: Offline parser reads simulator log, re-evaluates `full`/`empty` vs `write`/`read`  
**Why**: Catches corner cases simulator might miss (e.g., assertion disabled, log-only runs); CI-friendly

---

## Verification Closure

| Check | Method | Result |
|-------|--------|--------|
| Functional (Directed) | Reset, idle, write, read, simultaneous, overflow, underflow, reset-during-active | PASS (v1.0→v2.0) |
| Random Stress | `MODE=1`, 10k cycles, constrained `wt_en`/`rd_en`/`rst_n` | PASS |
| Assertions | `full`/`empty` consistency, pointer bounds, `ct` tracking, pulse width | PASS (EDA Playground) |
| Python Log Analysis | `fifo_log1.txt` + `fifo_verify.py` → 0 violations reported | PASS |
| Covergroup | Written, requires VCS/Questa (Icarus unsupported) | Pending |

---

## Deep Dive Index

| Document | Content |
|----------|---------|
| `docs/architecture.md` | Block diagram, FSM state diagram, timing params, async expansion plan |
| `docs/waveform_analysis.md` | Key waveforms: reset, write, read, simultaneous, overflow, underflow, reset-during |
| `docs/design_decisions.md` | 8 decisions: FSM encoding, count width, pointer strategy, pulse outputs, Python safety net, etc. |
| `docs/debug_log.md` | 6 debug cycles: ct width bug, ct toggle bug, output register refactor, counter overcount, case FSM, coverage tool gap |
| `CHANGELOG.md` | v1.0→v2.0 full diff (Keep a Changelog) |
| `WORKLOG.md` | Daily thinking/decision/AI trace |

---

## Roadmap (Target: `v2.0-fifo-async-gray`)

| Task | Focus | Technical Challenge |
|------|-------|---------------------|
| **F-01** | Async Dual-Clock + Gray Code | `wr_clk`/`rd_clk` domains, Gray encode/decode, dual-flop synchronizers, CDC-safe full/empty |
| **F-02** | Full Parameterization | `DEPTH` non-power-of-2 handling, `ASYNC=0/1` mode switch, `initial` param validation |
| **F-03** | SVA Assertions | `assert property` for full/empty/overflow/underflow, pointer monotonic, data integrity |
| **F-04** | Functional Coverage | `covergroup`: state×op cross, overflow/underflow bins, transition coverage |
| **F-05** | SV Rewrite + Interface | `interface fifo_if`, `modport`, `logic` types, packed struct, remove `reg`/`wire` mix |
| **F-06** | Enhanced Random + Regression | Weighted random (edge bias), seed parameterization, multi-seed Python regression script |
| **F-07** | Formal Verification Plan | Assumptions, properties, tool setup (Jasper) — or documented plan if tool unavailable |
| **F-08** | Release v2.0 | `git tag v2.0-fifo-async-gray`, complete README, all waveforms, release notes |

---

## Quick Start (EDA Playground)

```bash
# 1. Copy rtl/fifo_rtl.sv + tb/fifo_tb.sv to EDA Playground
# 2. Select: Icarus Verilog + EPWave
# 3. Set MODE=0 (directed) or MODE=1 (random) in TB
# 4. Run → Console shows PASS/FAIL, EPWave for waveforms
```

```systemverilog
// TB parameter (in fifo_tb.sv)
parameter MODE = 0;  // 0=directed, 1=random

// Key assertions (in fifo_rtl.sv)
assert_full:   assert property (@(posedge clk) disable iff (!rst_n) full   == (ct == DEPTH));
assert_empty:  assert property (@(posedge clk) disable iff (!rst_n) empty  == (ct == 0));
assert_ovf_pulse: assert property (@(posedge clk) disable iff (!rst_n) $rose(overflow) |-> ##1 !overflow);
```

---

## Repository Structure

```
.
├── rtl/
│   └── fifo_rtl.sv           # Parameterized sync FIFO, FSM, assertions
├── tb/
│   └── fifo_tb.sv            # Dual-mode TB, covergroup, pulse counting
├── py/
│   ├── fifo_verify.py        # Log parser: overflow/underflow detection
│   └── verification.py       # Additional utilities
├── sim/
│   ├── scripts/eda_playground_template.txt
│   ├── waveforms/            # PNG screenshots (to add)
│   └── reference/            # Curated specs/snippets
├── docs/
│   ├── architecture.md
│   ├── waveform_analysis.md
│   ├── design_decisions.md
│   └── debug_log.md
├── local_ref/                # Private: PPT, logs, legacy versions (gitignored)
├── .gitignore
├── CHANGELOG.md
├── WORKLOG.md
└── README.md
```

---

> **Repository**: `https://github.com/YingJ2506/Verilog-FIFO`  
> **Tag**: `v2.0-fifo-sync` (baseline) → `v2.0-fifo-async-gray` (target)