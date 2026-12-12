# Waveform Analysis - FIFO Project

> **⚠️ 版本提示**：本文檔描述 **同步 FIFO v2.0 (v2.0-fifo-sync)** 時序分析。非同步 Gray-code FIFO (v2.0-fifo-async-gray) 時序 (雙時脈、Gray pointer、同步器延遲、CDC full/empty) 待補充。

## Key Waveform Screenshots (to capture in `sim/waveforms/`)

| File | Scenario | Key Observations |
|------|----------|------------------|
| `fifo_reset.png` | Reset release | `ct=0`, `full=0`, `empty=1`, `wt_p=rd_p=0` |
| `fifo_write_burst.png` | Continuous write to full | `ct` increments, `full` rises at `ct==DEPTH`, `overflow` pulses on extra write |
| `fifo_read_burst.png` | Continuous read to empty | `ct` decrements, `empty` rises at `ct==0`, `underflow` pulses on extra read |
| `fifo_simul_wr_rd.png` | Simultaneous write/read | `ct` stable, `wt_p`/`rd_p` both increment, no overflow/underflow |
| `fifo_overflow.png` | Write when full | `overflow` 1-cycle pulse, `ct` unchanged, `full` stays high |
| `fifo_underflow.png` | Read when empty | `underflow` 1-cycle pulse, `ct` unchanged, `empty` stays high |
| `fifo_reset_during.png` | Reset during active | All signals return to reset state in 1 cycle |
| `fifo_random_mode.png` | MODE=1 random | `wt_en`/`rd_en`/`rst_n` toggling, assertions hold |

---

## Timing Analysis (v2.0 Sync FIFO)

### Write Operation (Single Cycle)
```
clk:       ┌─┐ ┌─┐ ┌─┐ ┌─┐
wt_en:     ──┐ └───┘ └───┘
din:       ───┐D1┘ └───┐D2┘
wt_p:      0──▶1──▶2──▶3
ct:        0──▶1──▶2──▶3
full:      0──────────▶1 (at ct==DEPTH)
overflow:  ───────────▶▁ (1-cycle pulse on write when full)
```
- `wt_p` increments on rising edge when `wt_en=1` && `!full`
- `ct` increments same cycle
- `full` rises when `ct` reaches `DEPTH` (next cycle)
- `overflow` pulses only on write attempt when `full=1`

### Read Operation (Single Cycle)
```
clk:       ┌─┐ ┌─┐ ┌─┐ ┌─┐
rd_en:     ──┐ └───┘ └───┘
dout:      ───┐Q1┘ └───┐Q2┘
rd_p:      0──▶1──▶2──▶3
ct:        3──▶2──▶1──▶0
empty:     0──────────▶1 (at ct==0)
underflow: ───────────▁ (1-cycle pulse on read when empty)
```
- `dout_r` (and `dout`) updates same cycle as `rd_en=1` && `!empty`
- `rd_p` increments, `ct` decrements same cycle
- `empty` rises when `ct` reaches 0
- `underflow` pulses only on read attempt when `empty=1`

### Simultaneous Write + Read
```
clk:       ┌─┐ ┌─┐ ┌─┐
wt_en:     ──┐┌─┘ └───┐
rd_en:     ──┐└─┘ └───┐
wt_p:      0──▶1────▶2
rd_p:      0──▶1────▶2
ct:        1──▶1────▶1 (unchanged)
full/empty: 0─────────0
```
- `ct` stable (write + read cancel)
- Both pointers increment
- No overflow/underflow

### Reset During Active
```
clk:       ┌─┐ ┌─┐ ┌─┐
rst_n:     ──┐ └──────┐
wt_en:     ───────┐───┘
rd_en:     ───────┐───┘
ct:        3──▶2──▶0 (reset)
full:      0──────▶0
empty:     0──────▶1
overflow:  0──────▶0
underflow: 0──────▶0
```
- Synchronous reset: all registers clear on next `posedge clk` after `rst_n=0`
- 1-cycle latency from `rst_n` assertion to clean state

---

## Verification Coverage (Waveform-Confirmed)

| Test | Directed (MODE=0) | Random (MODE=1) | Key Waveform Check |
|------|-------------------|-----------------|-------------------|
| Reset | ✅ | ✅ | `ct=0`, `full=0`, `empty=1` in 1 cycle |
| Write to Full | ✅ | ✅ | `full` rises at `ct==DEPTH`, `overflow` pulse |
| Read to Empty | ✅ | ✅ | `empty` rises at `ct==0`, `underflow` pulse |
| Simultaneous W/R | ✅ | ✅ | `ct` stable, both pointers increment |
| Reset During Active | ✅ | ✅ | Clean state in 1 cycle |
| Overflow Pulse | ✅ | ✅ | 1-cycle width, `pre_overflow` edge detect works |
| Underflow Pulse | ✅ | ✅ | 1-cycle width, `pre_underflow` edge detect works |
| Random Stress | N/A | ✅ | No assertion failures over 10k cycles |

---

## Anomaly Catalog (Historical)

| Anomaly | Version | Root Cause | Fix Verified In Waveform |
|---------|---------|------------|--------------------------|
| `full` stuck high after reset | v1.0 | `ct [3:0]` wraps at 16→0 | v1.2: `ct [4:0]`, `full` rises only at `ct==16` |
| `ct` oscillates 1↔0 on simultaneous W/R | v1.0 | `if-else` missed simultaneous case | v1.2: 3-condition logic, `ct` stable |
| `dout` glitches on read | v1.1 | `dout` assigned in `always_ff` | v1.2: `dout_r` + `assign`, clean |
| `overflow` counted multiple cycles | v1.3 | Level signal, not pulse | v1.4: 1-cycle pulse + `pre_overflow` edge detect |
| `underflow` same as above | v1.3 | Level signal | v1.4: pulse + edge detect |

---

## Waveform Capture Checklist (for `sim/waveforms/`)

- [ ] `fifo_reset.png` — Reset release, clean initial state
- [ ] `fifo_write_16.png` — 16 writes to full, `full` rise, `overflow` pulse
- [ ] `fifo_read_16.png` — 16 reads to empty, `empty` rise, `underflow` pulse
- [ ] `fifo_simul_10.png` — 10 cycles simultaneous, `ct` stable
- [ ] `fifo_overflow_pulse.png` — Single-cycle `overflow` width
- [ ] `fifo_underflow_pulse.png` — Single-cycle `underflow` width
- [ ] `fifo_reset_during.png` — Mid-operation reset recovery
- [ ] `fifo_random_100.png` — MODE=1, 100 cycles random, assertions hold
- [ ] `fifo_random_10k.png` — MODE=1, 10k cycles, no violations

---

## Related Documents
- `architecture.md` — FSM, timing, async expansion
- `design_decisions.md` — Decisions behind waveforms
- `debug_log.md` — Anomaly root causes
- `../CHANGELOG.md` — Version history
- `../WORKLOG.md` — Daily trace