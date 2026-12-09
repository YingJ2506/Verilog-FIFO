# Changelog - FIFO Project

All notable changes documented per [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [Unreleased] - v2.0 Development Head (Async Gray-code)

### Planned
- Async dual-clock (`wr_clk`/`rd_clk`) with Gray code pointers
- Dual-flop synchronizers for cross-domain pointer passing
- Full parameterization (`DEPTH` non-power-of-2, `ASYNC` mode switch)
- SVA `assert property` suite + `covergroup` functional coverage
- SystemVerilog `interface` + `modport` + `logic` rewrite
- Weighted random regression + multi-seed Python script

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
| `v2.0-fifo-sync` | (this release) | Parameterized, FSM, assertions, random TB, Python analysis |
| `v2.0-fifo-async-gray` | (planned) | Async dual-clock, Gray code, SVA, coverage, SV interface |

---

## Commit Convention

```
<type>(<scope>): <subject>

<body>

<footer>
```

Types: `feat` | `refactor` | `fix` | `doc` | `test` | `release` | `chore`  
Scopes: `fifo` | `tb` | `rtl` | `py` | `docs` | `common`