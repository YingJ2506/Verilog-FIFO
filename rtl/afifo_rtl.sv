module afifo_rtl #(
  parameter int DEPTH = 16,
  parameter int WIDTH = 8
)(
//   write domain
  input logic wt_clk,
  input logic wt_rst_n,
  input logic wt_en,
  input logic [WIDTH-1:0]din,
  output logic full,
  output logic overflow,
  
//   read domain
  input logic rd_clk,
  input logic rd_rst_n,
  input logic rd_en,
  output logic [WIDTH-1:0]dout,
  output logic empty,
  output logic underflow
);
  localparam int ADDR_BITS = $clog2(DEPTH);  // as math.ceil(math.log2(depth))  0~16 => 16+1
  localparam int PTR_BITS = ADDR_BITS + 1;  // pointer bits, 4+1=5 bits, for 16 depth

  logic [WIDTH-1:0]mem[0:DEPTH-1];   // memory: 16depth in every bit (8bits)
  logic wt_fire, rd_fire;  // write and read fire signal
  logic [PTR_BITS-1:0] wgray_next, rgray_next; // next gray code for write and read
  logic full_next, empty_next;  // next full and empty signal   
  logic [PTR_BITS-1:0] wbin_next, rbin_next;  // next binary pointer for write and read
  logic [PTR_BITS-1:0] wbin, wgray; // write pointer binary and gray
  logic [PTR_BITS-1:0] rbin, rgray; // read pointer binary and gray
  logic [WIDTH-1:0]dout_r;        // for sequential logic output
  
// synchronization domain
  logic [PTR_BITS-1:0] wgray_sync, rgray_sync;  // gray code sync
  logic [PTR_BITS-1:0] wgray_f1, wgray_f2;  // 2-FF sync to read domain
  logic [PTR_BITS-1:0] rgray_f1, rgray_f2;  // 2-FF sync to write domain
  logic wt_rst_sync_n, rd_rst_sync_n;  // reset sync
  logic wt_rst_sync_f1, rd_rst_sync_f1;  // reset sync
  
  
// logic for write
  assign wt_fire  = wt_en && !full;  // write fire signal
  assign wbin_next = wbin + wt_fire;  // next write pointer binary
  assign wgray_next = (wbin_next >> 1) ^ wbin_next;  // binary to gray code
  assign rgray_sync = rgray_f2;  // combination logic for sync read gray code
  assign full_next = (wgray_next == {~rgray_sync[PTR_BITS-1:PTR_BITS-2], rgray_sync[PTR_BITS-3:0]});  // logic for full_next signal
  
  // write reset synchronizer
  always_ff @(posedge wt_clk or negedge wt_rst_n) begin
    if (!wt_rst_n) begin
      wt_rst_sync_f1 <= 0;
      wt_rst_sync_n <= 0;
    end else begin
      wt_rst_sync_f1 <= 1;
      wt_rst_sync_n <= wt_rst_sync_f1;
    end
  end


  always_ff @(posedge wt_clk or negedge wt_rst_sync_n) begin
    if (!wt_rst_sync_n) begin
      wbin <= 0;
      wgray <= 0;
      full <= 0;
      overflow <= 0;
    end else begin
      overflow <= 0;
      full <= full_next;
      if (wt_fire) begin
        mem[wbin[ADDR_BITS-1:0]] <= din; // write data to memory(low bits of write pointer)
        wbin <= wbin_next;
        wgray <= wgray_next;
      end else begin
        overflow <= wt_en && full;  // if write enable and full, then overflow
      end
    end
  end
  
  // read PTR sync to write domain
  always_ff @(posedge wt_clk or negedge wt_rst_sync_n) begin
    if (!wt_rst_sync_n) begin
      rgray_f1 <= 0;
      rgray_f2 <= 0;
    end else begin
      rgray_f1 <= rgray;
      rgray_f2 <= rgray_f1;
    end
  end
  
// logic for read  
  assign dout = dout_r;
  assign rd_fire  = rd_en && !empty;  // read fire signal
  assign rbin_next = rbin + rd_fire;  // next read pointer binary
  assign rgray_next = (rbin_next >> 1) ^ rbin_next;  // binary to gray code
  assign wgray_sync = wgray_f2;  // combination logic for sync write gray code
  assign empty_next = (rgray_next == wgray_sync);  // logic for empty_next signal
  
  // read reset synchronizer
  always_ff @(posedge rd_clk or negedge rd_rst_n) begin
    if (!rd_rst_n) begin
      rd_rst_sync_f1 <= 0;
      rd_rst_sync_n <= 0;
    end else begin
      rd_rst_sync_f1 <= 1;
      rd_rst_sync_n <= rd_rst_sync_f1;
    end
  end

  always_ff @(posedge rd_clk or negedge rd_rst_sync_n) begin
    if (!rd_rst_sync_n) begin
      rbin <= 0;
      rgray <= 0;
      dout_r <= 0;
      empty <= 1;
      underflow <= 0;
    end else begin
      underflow <= 0;
      empty <= empty_next;
      if (rd_fire) begin
        dout_r <= mem[rbin[ADDR_BITS-1:0]];  // read data from memory(low bits of read pointer)
        rbin <= rbin_next;
        rgray <= rgray_next;
      end else begin
        underflow <= rd_en && empty;  // if read enable and empty, then underflow
      end
    end 
  end
  
  // write PTR sync to read domain
  always_ff @(posedge rd_clk or negedge rd_rst_sync_n) begin
    if (!rd_rst_sync_n) begin
      wgray_f1 <= 0;
      wgray_f2 <= 0;
    end else begin
      wgray_f1 <= wgray;
      wgray_f2 <= wgray_f1;
    end
  end
  
  
  
//assert block  
  // for valid DEPTH
  if ((DEPTH < 4) || ((DEPTH & (DEPTH - 1)) != 0)) begin : g_invalid_depth
    initial begin
      $fatal(1, "DEPTH must be a power of 2 and at least 4");
    end
  end

  // Write domain assertions
  always @(posedge wt_clk) begin
    if (wt_rst_sync_n) begin
      assert (wbin[ADDR_BITS-1:0] < DEPTH) 
        else $fatal(1, "RTL Fail: Write pointer overflow at time %t: wbin=%0d", $time, wbin);
    end
  end
  
  // Read domain assertions  
  always @(posedge rd_clk) begin
    if (rd_rst_sync_n) begin
      assert (rbin[ADDR_BITS-1:0] < DEPTH) 
        else $fatal(1, "RTL Fail: Read pointer overflow at time %t: rbin=%0d", $time, rbin);
    end
  end  
  
endmodule