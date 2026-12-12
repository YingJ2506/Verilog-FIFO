# Changelog - FIFO Project

All notable changes documented per [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [2.1.0] - 2026-12-12 - Tag: v2.0-fifo-async-gray

### Added
- **Async Dual-Clock FIFO**: `wt_clk`/`rd_clk` independent clock domains
- **Gray Code Pointers**: Binary local pointers (`wbin`/`rbin`) for memory addressing/increment; Gray pointers (`wgray`/`rgray`) for cross-domain synchronization
- **Dual-Flop Synchronizers**: `rgray → rgray_f1 → rgray_f2` (to write domain), `wgray → wgray_f1 → wgray_f2` (to read domain)
- **CDC-Safe Full/Empty**: `full_next` via MSB-inverted Gray comparison; `empty_next` via Gray equality; updated every local clock edge
- **Per-Domain Reset Synchronizers**: 2-FF reset sync (`wt_rst_sync_n`/`rd_rst_sync_n`) with async assert / sync deassert
- **Pulse Overflow/Underflow**: Single-cycle pulse on blocked write/read; edge-detect counting in TB
- **Registered Output**: `dout_r` + `assign dout = dout_r` — glitch-free, 1-cycle latency
- **DEPTH Validation**: Elaborate-time `$fatal` if not power of 2 or < 4
- **Parameterization**: `WIDTH`, `DEPTH`, auto-computed `ADDR_BITS=$clog2(DEPTH)`, `PTR_BITS=ADDR_BITS+1`
- **SVA Assertions**: Pointer address bounds (`wbin[ADDR_BITS-1:0] < DEPTH`, `rbin[ADDR_BITS-1:0] < DEPTH`)
- **Dual-Domain TB**: 100MHz/71.43MHz clocks; directed tests (reset, basic, ovf/udf, wrap, stress); per-domain reset tasks; Gray/sync observation display
- **Scoreboard**: SystemVerilog `afifo_scoreboard` class with write queue (`wr_q [$]`), `write_predict`/`check_read`/`clear`/`report`, automatic PASS/FAIL result, `#1` NBA settle handling for registered output
- **Random/Concurrent Tests**: `random_test`, `concurrent read/write`, `reset-in-process` (commented, ready to enable)
- **Verilator Verification**: Compile, simulation, and VCD waveform generation verified locally on Verilator 5.044; 7 `WIDTHEXPAND`/`WIDTHTRUNC` warnings acknowledged as implicit bit-width extension/truncation, non-functional, deferred for coding-style discussion
- **EDA Playground**: Project saved at `https://www.edaplayground.com/x/Fxqt` for demonstration and continued verification

### Fixed
- **Reset Synchronizer Sensitivity**: Downstream blocks now use synced reset (`wt_rst_sync_n`/`rd_rst_sync_n`) in sensitivity list
- **Gray Pointer as Address**: Corrected to use binary pointer LSBs for memory indexing
- **Flag Update Timing**: `full`/`empty` updated every cycle, not only on `fire`
- **Full Condition Formula**: Standard MSB-inverted Gray comparison for power-of-2 depth
- **DEPTH Guard Condition**: Fixed inverted logic (now fatal on invalid depth)

### Changed
- Module rename: `afifo_rtl_1` → `afifo_rtl`, `afifo_tb_1` → `afifo_tb`
- File rename: `fifo_rtl.sv` → `afifo_rtl.sv`, `fifo_tb.sv` → `afifo_tb.sv`
- Reset interface: active-high `wt_rst`/`rd_rst` → active-low `wt_rst_n`/`rd_rst_n`
- Pointer scheme: Binary counter crossing → Binary local + Gray cross-domain

## [2.0.0] - 2025-11-02 - Tag: v2.0-fifo-sync

### Added
- **FSM Rewrite**: 4-state enum (`IDLE`, `READ_ONLY`, `WRITE_ONLY`, `WRITE_READ`) with `always_comb`/`always_ff` separation
- **Parameterized `LOG_WIDTH`**: Auto-computed `$clog2(DEPTH)`, supports non-power-of-2 depths
- **Count Register Fix**: `logic [LOG_WIDTH:0] ct` — 5 bits for DEPTH=16 (fixes v1.0 `ct==16` wrap bug)
- **Pre-Judge Pointer Update**: Compute `next_full/empty` from `ct` before pointer update, single-cycle pulse outputs
- **Pulse Overflow/Underflow**: `overflow`/`underflow` asserted 1 cycle only; `pre_overflow` edge detection for exact counting
- **Output Register + Assign**: `dout_r` + `assign dout = dout_r` — glitch-free, formal-friendly
- **Dual-Mode TB**: `MODE=0` (directed) / `MODE=1` (constrained random) in single TB
- **Covergroup**: `state × operation` cross, overflow/underflow bins (requires VCS/Questa)
- **Python Log Analysis**: `fifo_verify.py` parses `fifo_log*.txt`, detects violations offline
- **Assertions**: `full`↔`ct==DEPTH`, `empty`↔`ct==0`, pointer bounds, `ct` tracking, pulse width=1

### Fixed
- **v1.0 Count Width Bug**: `ct [3:0]` → `ct [4:0]` (DEPTH=16 needs 5 bits)
- **v1.0 CT Toggle Bug**: `wt_en & rd_en` simultaneous caused `ct` to oscillate 1→0→1; merged into 3-condition logic with `else`
- **v1.0 Output Latch Risk**: `dout` as `reg` → `dout_r` + `assign dout`
- **TB Counter Overcount**: Level `overflow`/`underflow` → pulse + `pre_` edge detection

### Changed
- TB unified: single `MODE` parameter switches directed ↔ random
- Pointer logic: "judge then act" replaces "act then judge"
- Coding style: `case` FSM, `enum`, `logic` types, packed structs

## [1.3.0] - 2025-08-20

### Added
- FSM with `case` + `enum` (4 states)
- `overflow`/`underflow` output signals
- `overflow_count`/`underflow_count` in TB
- Random `wt_en`/`rd_en`/`rst_n` in TB
- `MODE` parameter for directed vs random

### Fixed
- `dout` from `reg` → `wire` (assign from `dout_r`)
- `else` block added to all combinational blocks (no latch)
- `assert` for `full`/`empty`/`ct` consistency

## [1.2.0] - 2025-07-08

### Added
- `dout_r` + `assign dout` pattern
- `$display` in TB
- `assert` in RTL + TB for `full`/`empty`/`ct`
- Random `wt_en`/`rd_en` in TB

### Fixed
- `ct` width `[3:0]` → `[4:0]` (DEPTH=16 fix)
- CT logic merged 3 conditions + `else`

## [1.1.0] - 2025-06-30

### Added
- SystemVerilog conversion (`.sv`)
- Parameterized `DATA_WIDTH`, `DEPTH`
- Basic `assert` in RTL

## [1.0.0] - 2025-06-29 - Tag: v1.0-fifo-sync

### Added
- Basic synchronous FIFO (Verilog)
- 8-bit data, 16-depth
- Basic TB with directed tests
- EDA Playground validated

---

## Version Tag Mapping

| Tag | Commit | Description |
|-----|--------|-------------|
| `v1.0-fifo-sync` | <initial> | Baseline: Verilog sync FIFO + basic TB |
| `v2.0-fifo-sync` | 65fff7f | Parameterized, FSM, assertions, random TB, Python analysis |
| `v2.0-fifo-async-gray` | 9d22c0d | Async dual-clock, Gray code, dual-flop sync, per-domain reset sync |

---

## Commit Convention

```
<type>(<scope>): <subject>

<body>

<footer>
```

Types: `feat` | `refactor` | `fix` | `doc` | `test` | `release` | `chore`  
Scopes: `fifo` | `tb` | `rtl` | `py` | `docs` | `common`