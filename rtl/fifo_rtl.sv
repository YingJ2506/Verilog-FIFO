module afifo_rtl_1 #(
  parameter DEPTH = 16,
  parameter WIDTH = 8
)(
//   write domain
  input logic wt_clk,
  input logic wt_rst,
  input logic wt_en,
  input logic [WIDTH-1:0]din,
  output logic full,
  output logic overflow,
  
//   read domain
  input logic rd_clk,
  input logic rd_rst,  
  input logic rd_en,
  output logic [WIDTH-1:0]dout,
  output logic empty,
  output logic underflow
);
  localparam LOG_WIDTH = $clog2(DEPTH);  // as math.ceil(math.log2(depth))  0~16 => 16+1

  logic [WIDTH-1:0]mem[0:DEPTH-1];   // memory: 16depth in every bit (8bits)
  
  logic [LOG_WIDTH-1:0]wt_p, rd_p;  // pointer in write and read, for memory, 16=2^4, enough to save
  logic [LOG_WIDTH:0]wt_ct, rd_ct;    // count in write and read, (0~16) need 17 counts, 4+1 bits
  logic [WIDTH-1:0]dout_r;        // for sequential logic output
  
// synchronization domain
  logic [LOG_WIDTH:0] wt_ct_sync;  // write ct sync to read domain
  logic [LOG_WIDTH:0] rd_ct_sync;  // read ct sync to write domain
  logic [LOG_WIDTH:0] wt_ct_f1, wt_ct_f2;  // 2-FF sync in write
  logic [LOG_WIDTH:0] rd_ct_f1, rd_ct_f2;  // 2-FF sync in read
  
  
// logic for write
  assign full = (wt_ct[LOG_WIDTH] ^ rd_ct_sync[LOG_WIDTH]) && (wt_ct[LOG_WIDTH-1:0] == rd_ct_sync[LOG_WIDTH-1:0]);  // logic for full signal
  assign rd_ct_sync = rd_ct_f2;    // combination logic for sync read count
  
  always_ff @(posedge wt_clk or posedge wt_rst) begin
    if (wt_rst) begin
      wt_p <= 0;
      wt_ct <= 0;
      overflow <= 0;
    end else begin
      overflow <= 0;
      if (wt_en) begin
        if (!full) begin
          mem[wt_p] <= din;
          wt_p <= (wt_p == DEPTH - 1) ? 0 : (wt_p + 1);
          wt_ct <= wt_ct + 1;
        end else begin
          overflow <= 1;
        end
      end
    end
  end
  
  // read ct sync to write domain
  always_ff @(posedge wt_clk or posedge wt_rst) begin
    if (wt_rst) begin
      rd_ct_f1 <= 0;
      rd_ct_f2 <= 0;
    end else begin
      rd_ct_f1 <= rd_ct;
      rd_ct_f2 <= rd_ct_f1;
    end
  end
  
// logic for read  
  assign empty = (rd_ct == wt_ct_sync);
  assign dout = dout_r;
  assign wt_ct_sync = wt_ct_f2;    // combination logic for sync read count  
  
  always_ff @(posedge rd_clk or posedge rd_rst) begin
    if (rd_rst) begin
      rd_p <= 0;
      rd_ct <= 0;
      dout_r <= 0;
      underflow <= 0;
    end else begin
      underflow <= 0;
      if (rd_en) begin
        if (!empty) begin
          dout_r <= mem[rd_p];
          rd_p <= (rd_p == DEPTH - 1) ? 0 : (rd_p + 1);
          rd_ct <= rd_ct + 1;
        end else begin
          underflow <= 1;
        end
      end 
    end
  end
  
  // write ct sync to read domain
  always_ff @(posedge rd_clk or posedge rd_rst) begin
    if (rd_rst) begin
      wt_ct_f1 <= 0;
      wt_ct_f2 <= 0;
    end else begin
      wt_ct_f1 <= wt_ct;
      wt_ct_f2 <= wt_ct_f1;
    end
  end
  
  
  
//assert block  
  // Write domain assertions
  always @(posedge wt_clk) begin
    if (!wt_rst) begin
      assert (wt_p < DEPTH) 
        else $error("RTL Fail: Write pointer overflow at time %t: wt_p=%0d", $time, wt_p);
    end
  end
  
  // Read domain assertions  
  always @(posedge rd_clk) begin
    if (!rd_rst) begin
      assert (rd_p < DEPTH) 
        else $error("RTL Fail: Read pointer overflow at time %t: rd_p=%0d", $time, rd_p);
    end
  end  
  
endmodule