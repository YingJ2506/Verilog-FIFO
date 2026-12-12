# Debug Log - FIFO Project

> **⚠️ 版本提示**：本文檔記錄 **同步 FIFO v1.0~v2.0 (v2.0-fifo-sync)** 除錯過程 (DBG-FIFO-001~006)。非同步 Gray-code FIFO (v2.0-fifo-async-gray) 除錯記錄見 `local_ref/async_fifo_gray_pointer_learning_2026-12-09.md`、`WORKLOG.md` 2026-12-09/12-12。

## Debug Index

| ID | Date | Version | Module | Symptom | Root Cause | Fix |
|----|------|---------|--------|---------|------------|-----|
| DBG-FIFO-001 | 2025-07 | v1.0→v1.1 | RTL `ct` | `full` stuck high after reset | `ct [3:0]` wraps at 16→0 | `ct [LOG_WIDTH:0]` (5 bits) |
| DBG-FIFO-002 | 2025-07 | v1.1→v1.2 | RTL `ct` | `ct` oscillates 1↔0 on simultaneous W/R | `if-else` missed simultaneous case | 3-condition logic + `else` |
| DBG-FIFO-003 | 2025-07 | v1.1→v1.2 | RTL `dout` | `dout` glitches on read | Direct assign in `always_ff` | `dout_r` + `assign dout` |
| DBG-FIFO-004 | 2025-08 | v1.3→v1.4 | TB counters | `overflow_count` overcounts | Level signal, not pulse | Pulse + `pre_overflow` edge detect |
| DBG-FIFO-005 | 2025-08 | v1.3 | RTL FSM | `if-else` FSM latches inferred | Incomplete `if-else` in `always_ff` | `always_comb` + `always_ff` enum |
| DBG-FIFO-006 | 2025-08 | v1.3 | TB covergroup | `covergroup` syntax error in Icarus | Tool unsupported | Document: needs VCS/Questa |

---

## Detailed Debug Records

### DBG-FIFO-001: `full` Stuck High After Reset

**Date**: 2025-07-05  
**Version**: v1.0 → v1.1  
**Module**: RTL `fifo_rtl.sv` — count register `ct`

**Symptom**
- After reset release, `full` immediately goes high and stays high
- No write operations performed, FIFO should be empty
- `empty` also behaves incorrectly

**Hypotheses**
1. Reset not propagating to `ct` register
2. `full` logic inverted
3. `ct` register width too small, wrapping at 16→0

**Verification**
- Added `$display("ct=%d, full=%b, empty=%b", ct, full, empty)` in TB
- Observed: `ct` shows 0 after reset, but `full=1`
- Checked `full` logic: `assign full = (ct == 16)` — correct
- Checked `ct` declaration: `logic [3:0] ct` — **only 4 bits**
- DEPTH=16 requires `ct` range 0..16 (17 values), 4 bits only covers 0..15
- When `ct` increments from 15→16, wraps to 0 → `full` stays high

**Root Cause**
`ct` declared as `logic [3:0]` (4 bits) but needs to represent 0..DEPTH (0..16 = 17 values = 5 bits).

**Fix**
```systemverilog
// Before
logic [3:0] ct;

// After
parameter int LOG_WIDTH = $clog2(DEPTH);  // 4 for DEPTH=16
logic [LOG_WIDTH:0] ct;  // 5 bits: 0..16
```

**Verification After Fix**
- Reset → `ct=0`, `full=0`, `empty=1` ✅
- Write 16 times → `ct=16`, `full=1` ✅
- Write 17th time → `overflow` pulse, `ct` stays 16 ✅

**Lesson**
- Always size counters for `max_value + 1` (inclusive range)
- Use `$clog2(DEPTH)` for pointer bits, `+1` for count bits
- Parameterize so it auto-scales with `DEPTH`

---

### DBG-FIFO-002: `ct` Oscillates on Simultaneous Write/Read

**Date**: 2025-07-08  
**Version**: v1.1 → v1.2  
**Module**: RTL `fifo_rtl.sv` — count update logic

**Symptom**
- When `wt_en=1` && `rd_en=1` simultaneously, `ct` toggles 1→0→1→0 each cycle
- Expected: `ct` should remain stable (write + read cancel)
- Waveform shows `ct` alternating instead of holding

**Hypotheses**
1. Pointer update order wrong (read before write or vice versa)
2. `ct` update logic has conflicting assignments
3. `if-else` chain misses simultaneous case

**Verification**
- Added `$display` for `wt_en`, `rd_en`, `ct`, `wt_p`, `rd_p`
- Observed: both pointers increment correctly, but `ct` goes 1→0→1
- Code review: `always_ff` had:
```systemverilog
if (wt_en && !full) begin ct <= ct + 1; end
else if (rd_en && !empty) begin ct <= ct - 1; end
```
- When both `wt_en` && `rd_en` true: first `if` matches (write), `ct+1`, but read path not executed
- Next cycle: `ct` changed, conditions re-evaluated → oscillation

**Root Cause**
`if-else` chain only handles mutually exclusive cases. Simultaneous write/read falls through incorrectly — write executes, read ignored, `ct` increments when it should stay stable.

**Fix**
```systemverilog
// Three explicit conditions + else
if (wt_en && rd_en) begin
    // Simultaneous: ct unchanged, both pointers increment
    if (!next_full && !next_empty) begin
        wt_p <= wt_p + 1;
        rd_p <= rd_p + 1;
    end
end else if (wt_en && !next_full) begin
    ct <= ct + 1;
    wt_p <= wt_p + 1;
end else if (rd_en && !next_empty) begin
    ct <= ct - 1;
    rd_p <= rd_p + 1;
end
```

**Verification After Fix**
- Simultaneous W/R for 100 cycles → `ct` stable ✅
- Both pointers increment each cycle ✅
- No overflow/underflow pulses ✅

**Lesson**
- `if-else` chains are dangerous for concurrent conditions
- Always add explicit simultaneous case or use `case` on concatenated signals
- Prefer `always_comb` + `case` for complex combinational logic

---

### DBG-FIFO-003: `dout` Glitches on Read

**Date**: 2025-07-15  
**Version**: v1.1 → v1.2  
**Module**: RTL `fifo_rtl.sv` — output `dout`

**Symptom**
- Waveform shows `dout` has narrow glitches (sub-cycle pulses) on read transitions
- `dout` should be stable between reads
- Glitches appear at `posedge clk` when `rd_en` asserts

**Hypotheses**
1. `dout` assigned in `always_ff` with combinational path
2. Memory read has combinational delay showing on output
3. No output register isolating memory from output port

**Verification**
- Waveform zoom: glitch width < 1ns, at `posedge clk`
- Code: `dout` assigned directly in `always_ff`:
```systemverilog
always_ff @(posedge clk) begin
    if (rd_en && !empty) dout <= memory[rd_p];
end
```
- Memory read is combinational (`memory[rd_p]`), assigned to `dout` in sequential block
- But `memory[rd_p]` itself is combinational read → glitch propagates

**Root Cause**
`dout` assigned directly from combinational memory read in sequential block. No output register to isolate timing.

**Fix**
```systemverilog
// Add output register
logic [DATA_WIDTH-1:0] dout_r;
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) dout_r <= '0;
    else if (rd_en && !empty) dout_r <= memory[rd_p];
end
assign dout = dout_r;  // Pure combinational output
```

**Verification After Fix**
- Waveform: `dout` clean, no glitches ✅
- Output changes only at `posedge clk` after valid read ✅
- Formal: `dout_r` register observable, `assign` transparent

**Lesson**
- Always use output register + `assign` for module outputs
- Separates timing (sequential) from connectivity (combinational)
- Enables formal verification, glitch-free outputs

---

### DBG-FIFO-004: TB Overflow/Underflow Counter Overcounts

**Date**: 2025-08-10  
**Version**: v1.3 → v1.4  
**Module**: TB `fifo_tb.sv` — event counting

**Symptom**
- `overflow_count` much higher than actual overflow events
- Writing to full FIFO for 5 cycles → `overflow_count` = 5 instead of 1
- Same for `underflow_count`

**Hypotheses**
1. `overflow` is level signal (stays high while condition holds)
2. TB counts every cycle `overflow==1` instead of events
3. Need edge detection for event counting

**Verification**
- Waveform: `overflow` stays high for 5 consecutive cycles during continuous write-to-full
- TB code: `if (overflow) overflow_count++;` — executes every cycle
- Actual events: only first write-to-full is real violation, rest are "already full" not new violations

**Root Cause**
`overflow` implemented as level signal (high while `wt_en && full`). TB counts level, not events.

**Fix**
```systemverilog
// RTL: Make overflow a 1-cycle pulse
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) overflow <= 1'b0;
    else begin
        overflow <= 1'b0;  // Default clear
        if (wt_en && next_full) overflow <= 1'b1;  // Pulse only on violation cycle
    end
end

// TB: Edge detection for exact counting
logic pre_overflow;
always_ff @(posedge clk) pre_overflow <= overflow;
wire overflow_event = overflow & ~pre_overflow;
if (overflow_event) overflow_count++;
```

**Verification After Fix**
- Write to full for 10 cycles → `overflow_count` = 1 ✅
- Waveform: `overflow` single-cycle spike ✅
- Assertion: `assert_ovf_pulse: $rose(overflow) |-> ##1 !overflow` passes ✅

**Lesson**
- Status flags (`full`, `empty`) = level
- Event flags (`overflow`, `underflow`) = pulse
- TB must use edge detection (`signal & ~signal_dly`) for event counting
- Assert pulse width with `$rose(...) |-> ##1 !...`

---

### DBG-FIFO-005: FSM `if-else` Infers Latches

**Date**: 2025-08-15  
**Version**: v1.3  
**Module**: RTL `fifo_rtl.sv` — FSM logic

**Symptom**
- Lint warning: "inferred latch for `next_state`"
- Simulation mismatch: state machine occasionally holds previous state
- `if-else` chain in `always_ff` for state transitions

**Hypotheses**
1. `if-else` in `always_ff` doesn't cover all input combinations
2. Missing `else` clause for default state
3. Combinational logic mixed with sequential in same block

**Verification**
- Code: `always_ff @(posedge clk) begin ... if (wt_en && rd_en) next_state=WRITE_READ; else if (wt_en) next_state=WRITE_ONLY; ... end`
- Missing `else` for `{wt_en=0, rd_en=0}` → `IDLE`
- Lint: "incomplete case, latch inferred for `next_state`"

**Root Cause**
`if-else` in sequential block for combinational next-state logic. Incomplete coverage → latch inference.

**Fix**
```systemverilog
// Split: combinational next-state + sequential state register
typedef enum logic [1:0] {IDLE, READ_ONLY, WRITE_ONLY, WRITE_READ} state_t;
state_t state, next_state;

always_comb begin
    next_state = state;
    unique case ({wt_en, rd_en})
        2'b00: next_state = IDLE;
        2'b01: next_state = READ_ONLY;
        2'b10: next_state = WRITE_ONLY;
        2'b11: next_state = WRITE_READ;
        default: next_state = IDLE;
    endcase
end

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) state <= IDLE;
    else state <= next_state;
    // Output/update logic here
end
```

**Verification After Fix**
- Lint: zero latch warnings ✅
- Simulation: state transitions deterministic ✅
- Formal: `assert ($onehot(state))` passes ✅

**Lesson**
- Never put combinational next-state logic in `always_ff`
- Use `always_comb` + `case` for next-state, `always_ff` for state register
- `always_comb` forces full assignment → no latch possible

---

### DBG-FIFO-006: Covergroup Syntax Error in Icarus

**Date**: 2025-08-20  
**Version**: v1.3  
**Module**: TB `fifo_tb.sv` — functional coverage

**Symptom**
- Compile error: "syntax error near `covergroup`"
- Icarus Verilog (EDA Playground) doesn't support `covergroup`

**Hypotheses**
1. Syntax error in covergroup definition
2. Tool limitation: Icarus doesn't implement coverage
3. Missing compile flags

**Verification**
- Minimal `covergroup` test: same error
- Icarus documentation: "Functional coverage not implemented"
- VCS/Questa support it natively

**Root Cause**
Tool limitation: Icarus Verilog does not support SystemVerilog `covergroup`.

**Decision**
```systemverilog
// Keep covergroup code (standard SV), document tool requirement
covergroup fifo_cg @(posedge clk);
    // ... coverage points ...
endgroup
fifo_cg cg_inst = new();

// README note: "Covergroup requires VCS/Questa; Icarus ignores silently"
```

**Rationale**
- Code is standard SystemVerilog, portable
- No cost: Icarus ignores, no sim impact
- Ready when VCS/Questa available
- Documents verification intent

**Lesson**
- Write standard SV features even if current tool unsupported
- Document tool requirements clearly
- Don't remove verification infrastructure for tool gaps

---

## Debug Methodology Summary

| Step | Action | Tools |
|------|--------|-------|
| 1. Reproduce | Minimal test case, waveform capture | EDA Playground, EPWave |
| 2. Hypothesize | List 3-5 causes, rank by likelihood | Code review, experience |
| 3. Verify | `$display`, waveform zoom, assertions | EPWave, `$display`, SVA |
| 4. Root Cause | Isolate to specific line/condition | Waveform + code correlation |
| 5. Fix | Minimal change, add assertion | Refactor, add SVA |
| 6. Regress | Full test suite (directed + random) | MODE=0 + MODE=1 |
| 7. Document | Enter in `debug_log.md`, link to decision | This log, `design_decisions.md` |

---

## Related Documents
- `design_decisions.md` — Decisions driven by these bugs
- `waveform_analysis.md` — Waveforms showing bugs/fixes
- `architecture.md` — FSM, timing context
- `../CHANGELOG.md` — Version fixes
- `../WORKLOG.md` — Daily trace