# Architecture Documentation - FIFO Project

> **⚠️ 版本提示**：本文檔描述 **同步 FIFO v2.0 (v2.0-fifo-sync)** 架構。非同步 Gray-code FIFO (v2.0-fifo-async-gray) 架構文檔待更新，參考 `README.md`、`local_ref/async_fifo_gray_pointer_learning_2026-12-09.md`、`WORKLOG.md` 2026-12-09/12-12 記錄。

## System Overview (v2.0 Sync)

```
                    ┌─────────────────────────────────────┐
                    │            fifo_rtl.sv              │
                    │  ┌─────────────────────────────┐    │
                    │  │   FIFO Core                 │    │
                    │  │  ┌─────┐ ┌─────┐ ┌───────┐  │    │
                    │  │  │ FSM │ │ CT  │ │ PTRS  │  │    │
                    │  │  │ 4-st│ │LOG_W│ │ wt_p  │  │    │
                    │  │  │ enum│ │+1   │ │ rd_p  │  │    │
                    │  │  └─────┘ └─────┘ └───────┘  │    │
                    │  └─────────────────────────────┘    │
                    │         │       │        │          │
                    └─────────┼───────┼────────┼──────────┘
                              ▼       ▼        ▼
                    ┌─────────────────────────────────────┐
                    │            Interface                │
                    ├─────────────────────────────────────┤
                    │ clk, rst_n                          │
                    │ din [DATA_WIDTH-1:0]                │
                    │ wt_en, rd_en                        │
                    │                                     │
                    │ dout [DATA_WIDTH-1:0]               │
                    │ full, empty                         │
                    │ overflow, underflow (1-cycle pulse) │
                    └─────────────────────────────────────┘
```

---

## Module: `fifo_rtl.sv`

### Parameters
| Parameter | Default | Description |
|-----------|---------|-------------|
| `DATA_WIDTH` | 8 | Data bus width |
| `DEPTH` | 16 | FIFO depth (entries) |
| `LOG_WIDTH` | `$clog2(DEPTH)` | Pointer/counter bit width (auto) |

### Interface
```systemverilog
module fifo_rtl #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH = 16,
    parameter int LOG_WIDTH = $clog2(DEPTH)
)(
    input  logic clk,
    input  logic rst_n,
    input  logic [DATA_WIDTH-1:0] din,
    input  logic wt_en,
    input  logic rd_en,
    output logic [DATA_WIDTH-1:0] dout,
    output logic full,
    output logic empty,
    output logic overflow,
    output logic underflow
);
```

### Internal Signals
| Signal | Width | Description |
|--------|-------|-------------|
| `memory` | `DATA_WIDTH` × `DEPTH` | Storage array |
| `wt_p` | `LOG_WIDTH` | Write pointer |
| `rd_p` | `LOG_WIDTH` | Read pointer |
| `ct` | `LOG_WIDTH+1` | Data count (0..DEPTH) |
| `state` | 2-bit enum | FSM state |
| `dout_r` | `DATA_WIDTH` | Registered output |
| `overflow`/`underflow` | 1-bit | Pulse (1-cycle) |

---

## FSM Design (4-State Enum)

### State Encoding
```systemverilog
typedef enum logic [1:0] {
    IDLE         = 2'b00,
    READ_ONLY    = 2'b01,
    WRITE_ONLY   = 2'b10,
    WRITE_READ   = 2'b11
} state_t;
```

### State Transition Logic (`always_comb`)
```systemverilog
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
```

### State Register + Output/Count Update (`always_ff`)
```systemverilog
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= IDLE;
        wt_p <= '0;
        rd_p <= '0;
        ct <= '0;
        dout_r <= '0;
        overflow <= 1'b0;
        underflow <= 1'b0;
    end else begin
        state <= next_state;
        
        // Pre-judge full/empty from ct (before pointer update)
        logic next_full  = (ct == DEPTH);
        logic next_empty = (ct == 0);
        
        // Pulse defaults
        overflow  <= 1'b0;
        underflow <= 1'b0;
        
        unique case (next_state)
            WRITE_ONLY: begin
                if (!next_full) begin
                    memory[wt_p] <= din;
                    wt_p <= wt_p + 1;
                    ct <= ct + 1;
                end else begin
                    overflow <= 1'b1;
                end
            end
            READ_ONLY: begin
                if (!next_empty) begin
                    dout_r <= memory[rd_p];
                    rd_p <= rd_p + 1;
                    ct <= ct - 1;
                end else begin
                    underflow <= 1'b1;
                end
            end
            WRITE_READ: begin
                // Simultaneous: write then read (or vice versa, ct unchanged)
                if (!next_full && !next_empty) begin
                    memory[wt_p] <= din;
                    wt_p <= wt_p + 1;
                    dout_r <= memory[rd_p];
                    rd_p <= rd_p + 1;
                    // ct unchanged
                end else if (!next_full && next_empty) begin
                    // Write to empty: write only
                    memory[wt_p] <= din;
                    wt_p <= wt_p + 1;
                    ct <= ct + 1;
                end else if (next_full && !next_empty) begin
                    // Read from full: read only
                    dout_r <= memory[rd_p];
                    rd_p <= rd_p + 1;
                    ct <= ct - 1;
                end else begin
                    // Full & empty impossible simultaneously
                    overflow <= 1'b1;
                    underflow <= 1'b1;
                end
            end
            default: begin // IDLE
                // Hold
            end
        endcase
    end
end
```

### Output Logic
```systemverilog
assign full  = (ct == DEPTH);
assign empty = (ct == 0);
assign dout  = dout_r;
```

---

## Assertions (EDA Playground: `-assert svaext`)

```systemverilog
// Full/Empty consistency
assert_full:   assert property (@(posedge clk) disable iff (!rst_n) full   == (ct == DEPTH));
assert_empty:  assert property (@(posedge clk) disable iff (!rst_n) empty  == (ct == 0));

// Count bounds
assert_ct_max: assert property (@(posedge clk) disable iff (!rst_n) ct <= DEPTH);
assert_ct_min: assert property (@(posedge clk) disable iff (!rst_n) ct >= 0);

// Pointer bounds
assert_wt_p:   assert property (@(posedge clk) disable iff (!rst_n) wt_p < DEPTH);
assert_rd_p:   assert property (@(posedge clk) disable iff (!rst_n) rd_p < DEPTH);

// Pulse width = 1 cycle
assert_ovf_pulse:  assert property (@(posedge clk) disable iff (!rst_n) $rose(overflow)  |-> ##1 !overflow);
assert_udf_pulse:  assert property (@(posedge clk) disable iff (!rst_n) $rose(underflow) |-> ##1 !underflow);

// CT tracks pointer delta (mod DEPTH)
assert_ct_track: assert property (@(posedge clk) disable iff (!rst_n) 
    ct == (wt_p - rd_p + DEPTH) % DEPTH);
```

---

## Timing Parameters (Default)

| Parameter | Value | Derivation |
|-----------|-------|------------|
| `DATA_WIDTH` | 8 | Byte-oriented |
| `DEPTH` | 16 | Small buffer |
| `LOG_WIDTH` | 4 | `$clog2(16)` |
| `ct` width | 5 | `LOG_WIDTH+1` (0..16) |

---

## Async Expansion Plan (F-01 Target)

```
                    ┌─────────────────────────────────────┐
                    │         Async FIFO (F-01)           │
                    │  ┌──────────────┐  ┌────────────┐   │
                    │  │ Write Domain │  │ Read Domain │   │
                    │  │   wr_clk     │  │   rd_clk    │   │
                    │  │  ┌────────┐  │  │  ┌────────┐ │   │
                    │  │  │ wr_ptr │──┼──┼─▶│ rd_ptr │ │   │
                    │  │  │ (Gray) │  │  │  │ (Gray) │ │   │
                    │  │  └────────┘  │  │  └────────┘ │   │
                    │  └──────┬───────┘  └──────┬───────┘   │
                    │         │                 │            │
                    │         ▼                 ▼            │
                    │  ┌─────────────────────────────┐      │
                    │  │   Synchronizers (2-flop)    │      │
                    │  │   wr_ptr_gray → rd_clk      │      │
                    │  │   rd_ptr_gray → wr_clk      │      │
                    │  └─────────────────────────────┘      │
                    └─────────────────────────────────────┘
```

### Key CDC Elements
| Element | Implementation |
|---------|----------------|
| Pointer Encoding | Gray code (1-bit change per increment) |
| Synchronizer | Dual-flop (`reg [1:0] sync_ff`) per domain |
| Full/Empty | `wr_ptr_gray == {~rd_ptr_gray[MSB], rd_ptr_gray[MSB-1:0]}` (async) |
| Data Path | Same `memory` array, dual-port or muxed |

---

## Related Documents
- `waveform_analysis.md` — Key waveforms, timing diagrams
- `design_decisions.md` — 8 decisions with trade-offs
- `debug_log.md` — 6 debug cycles
- `../CHANGELOG.md` — Version history
- `../WORKLOG.md` — Daily trace